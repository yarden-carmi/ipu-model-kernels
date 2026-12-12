import math
from types import SimpleNamespace

import torch
from torch import nn
from torch.nn import functional as F


TIED = {"base.lm_head.weight": "base.transformer.wte.weight"}


class Router(nn.Module):
    def __init__(self, d):
        super().__init__()
        self.layer_norm = nn.LayerNorm(d, eps=1e-6)
        self.static_alpha = nn.Parameter(torch.empty(2, 3))
        self.static_beta = nn.Parameter(torch.empty(2))
        self.dynamic_alpha_fn = nn.Parameter(torch.empty(d, 3))
        self.dynamic_beta_fn = nn.Parameter(torch.empty(d))
        self.dynamic_alpha_scale = nn.Parameter(torch.empty(1))
        self.dynamic_beta_scale = nn.Parameter(torch.empty(1))

    def read(self, streams):
        z = self.layer_norm(streams)
        alpha = self.static_alpha + self.dynamic_alpha_scale * (z @ self.dynamic_alpha_fn).tanh()
        beta = self.static_beta + self.dynamic_beta_scale * (z @ self.dynamic_beta_fn).tanh()
        mixed = alpha.transpose(-1, -2) @ streams
        return mixed[..., 0, :], mixed[..., 1:, :], beta.unsqueeze(-1)


class Attention(nn.Module):
    def __init__(self, d):
        super().__init__()
        self.c_q = nn.Linear(d, d, bias=False)
        self.c_k = nn.Linear(d, d, bias=False)
        self.c_v = nn.Linear(d, d, bias=False)
        self.c_proj = nn.Linear(d, d, bias=False)

    @staticmethod
    def rotate(x, cos, sin):
        a, b = x.unflatten(-1, (-1, 2)).unbind(-1)
        return torch.stack((a * cos - b * sin, a * sin + b * cos), -1).flatten(-2)

    def forward(self, x, cos, sin, mask, cache, idx):
        q = self.rotate(self.c_q(x).unflatten(-1, (-1, 128)), cos, sin)
        k = self.rotate(self.c_k(x).unflatten(-1, (-1, 128)), cos, sin)
        q = F.rms_norm(q, (128,)).transpose(1, 2)
        k = F.rms_norm(k, (128,)).transpose(1, 2)
        v = self.c_v(x).unflatten(-1, (-1, 128)).transpose(1, 2)
        if cache is not None:
            k, v = cache.update(k.contiguous(), v.contiguous(), idx)
        scores = (q @ k.transpose(-1, -2)) * (128 ** -0.5)
        if mask is not None:
            scores = scores + mask
        out = scores.softmax(-1) @ v
        return self.c_proj(out.transpose(1, 2).flatten(-2))


class Block(nn.Module):
    def __init__(self, d, eps):
        super().__init__()
        self.norm_1 = nn.RMSNorm(d, eps=eps)
        self.norm_2 = nn.RMSNorm(d, eps=eps)
        self.hc_attn = Router(d)
        self.hc_mlp = Router(d)
        self.attn = Attention(d)
        self.mlp = nn.ModuleDict(dict(fc=nn.Linear(d, 4*d, bias=False),
                                      proj=nn.Linear(4*d, d, bias=False)))

    def forward(self, x, cos, sin, mask, cache, idx):
        u, residual, beta = self.hc_attn.read(x)
        y = self.attn(self.norm_1(u), cos, sin, mask, cache, idx)
        x = residual + beta * y.unsqueeze(-2)
        u, residual, beta = self.hc_mlp.read(x)
        y = self.mlp.proj(self.mlp.fc(self.norm_2(u)).relu().square() * 0.5)
        return residual + beta * y.unsqueeze(-2)


class Injection(nn.Module):
    def __init__(self, d):
        super().__init__()
        self.dt_bias = nn.Parameter(torch.empty(d))
        self.A_log = nn.Parameter(torch.empty(d))
        self.B = nn.Parameter(torch.empty(d, d))

    def forward(self, x, p):
        dt = F.softplus(self.dt_bias)
        return x * (-dt * self.A_log.exp()).exp() + dt * (p @ self.B.T)


class Recurloop(nn.Module):
    def __init__(self, config):
        super().__init__()
        c = self.config = SimpleNamespace(**config)
        d = c.hidden_size
        c.norm_eps = config.get("norm_eps", 1e-5)
        c.eos_token_id = config.get("eos_token_id", 1)
        c.head_dim = 128
        c.num_attention_heads = c.num_key_value_heads = d // 128
        self.layers_per_pass = c.stage_depth * (c.core_iterations + 2)
        self.attention_layers = c.passes * self.layers_per_pass
        # The cache interface has no separate recurrent-state store. Reserve
        # trailing slots for cross-pass feedback, leaving attention indices dense.
        c.num_hidden_layers = self.attention_layers + c.passes - 1
        self.base = nn.Module()
        self.base.register_buffer("freqs_cis", torch.empty(1, c.max_position_embeddings, 1, 64, 2))
        t = self.base.transformer = nn.ModuleDict(dict(
            wte=nn.Embedding(c.vocab_size, d), ln_prelude=nn.RMSNorm(d, eps=c.norm_eps),
            adapter=Injection(d), C=nn.Linear(d, d, bias=False), ln_f=nn.RMSNorm(d, eps=c.norm_eps)))
        for name in ("prelude", "core_block", "coda"):
            t[name] = nn.ModuleList(Block(d, c.norm_eps) for _ in range(c.stage_depth))
        self.base.lm_head = nn.Linear(d, c.vocab_size, bias=False)
        self.base.lm_head.weight = t.wte.weight
        self.U = nn.Linear(d, d, bias=False)
        self.G = nn.Linear(d, d, bias=False)

    def port_embed(self, ids):
        return self.base.transformer.wte(ids)

    def port_tables(self, pos):
        cos, sin = self.base.freqs_cis[0, pos].unbind(-1)
        c = self.config
        shape = (c.max_position_embeddings, c.hidden_size)
        std = math.sqrt(2 / (5 * c.hidden_size))
        bound = math.erf(3 / math.sqrt(2))
        initial = []
        # Generate a canonical full-context seed per pass, then index by
        # position so that initialization does not depend on chunk length.
        for i in range(c.passes):
            rng = torch.Generator(device="cpu").manual_seed(42 + 1009*i)
            full = torch.randn(shape, generator=rng, device="cpu", dtype=torch.float32)
            full.uniform_(-bound, bound, generator=rng).erfinv_().mul_(std * math.sqrt(2))
            initial.append(full.to(pos.device)[pos])
        return (cos, sin, pos, *initial)

    def port_run(self, h, mask, tables, cache):
        cos, sin, pos = tables[:3]
        c, t = self.config, self.base.transformer
        e = h
        eos = (e == t.wte.weight[c.eos_token_id]).all(-1)
        second = e
        idx = 0
        for i in range(c.passes):
            z = torch.stack((e, second), -2)
            for block in t.prelude:
                z = block(z, cos, sin, mask, cache, idx)
                idx += 1
            p = t.ln_prelude(z)
            init = tables[3+i]
            x = torch.stack((init, init), -2)
            for _ in range(c.core_iterations):
                x = t.adapter(x, p)
                for block in t.core_block:
                    x = block(x, cos, sin, mask, cache, idx)
                    idx += 1
            x = t.C(x)
            for block in t.coda:
                x = block(x, cos, sin, mask, cache, idx)
                idx += 1
            h = x.sum(-2)
            if i + 1 < c.passes:
                final = self.port_norm()(h)
                if cache is None:
                    previous = F.pad(final[:, :-1], (0, 0, 1, 0))
                    boundary = F.pad(eos[:, :-1], (1, 0), value=True)
                else:
                    val = final.unflatten(-1, (-1, 128)).transpose(1, 2).contiguous()
                    key = eos[:, None, :, None].to(val.dtype).expand_as(val).contiguous()
                    key, val = cache.update(key, val, self.attention_layers + i)
                    j = (pos - 1).clamp_min(0)
                    previous = val.gather(2, j[:, None, :, None].expand(-1, c.num_key_value_heads, -1, 128))
                    previous = previous.transpose(1, 2).flatten(-2)
                    boundary = (pos == 0) | (key[:, 0, :, 0].gather(1, j) != 0)
                gate = self.G(F.rms_norm(e, (c.hidden_size,), eps=c.norm_eps)).sigmoid()
                f = F.rms_norm(self.U(previous) * gate, (c.hidden_size,), eps=c.norm_eps)
                scale = (e.square().mean(-1, keepdim=True) + c.norm_eps).sqrt()
                second = e + 0.3 * (f * scale).masked_fill(boundary.unsqueeze(-1), 0)
        return h

    def port_norm(self):
        return self.base.transformer.ln_f

    def port_head(self):
        return self.base.lm_head

    def forward(self, input_ids, use_cache=False):
        length = input_ids.size(1)
        if length > self.config.max_position_embeddings:
            raise ValueError("Input exceeds the checkpoint context length")
        pos = torch.arange(length, device=input_ids.device)
        mask = torch.zeros((length, length), device=pos.device, dtype=torch.float32)
        mask = mask.masked_fill(pos[None, :] > pos[:, None], float("-inf"))[None, None]
        tables = self.port_tables(pos[None, :].expand_as(input_ids))
        return self.port_head()(self.port_norm()(self.port_run(self.port_embed(input_ids), mask, tables, None)))


def build(config: dict) -> nn.Module:
    return Recurloop(config)
