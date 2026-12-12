"""Plain PyTorch inference for the Recurloop checkpoint."""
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

    def read(self, x):
        z = self.layer_norm(x)
        a = self.static_alpha + self.dynamic_alpha_scale * (z @ self.dynamic_alpha_fn).tanh()
        b = self.static_beta + self.dynamic_beta_scale * (z @ self.dynamic_beta_fn).tanh()
        y = a.transpose(-2, -1) @ x
        return y[..., 0, :], y[..., 1:, :], b.unsqueeze(-1)


class Attention(nn.Module):
    def __init__(self, d):
        super().__init__()
        self.c_q = nn.Linear(d, d, bias=False)
        self.c_k = nn.Linear(d, d, bias=False)
        self.c_v = nn.Linear(d, d, bias=False)
        self.c_proj = nn.Linear(d, d, bias=False)

    def forward(self, x, cos, sin, mask, cache, layer):
        q = self.rotate(self.c_q(x), cos, sin)
        k = self.rotate(self.c_k(x), cos, sin)
        v = self.c_v(x).unflatten(-1, (-1, 128)).transpose(1, 2)
        if cache is not None:
            k, v = cache.update(k, v, layer)
        scores = (q @ k.transpose(-2, -1)) * (128 ** -0.5)
        if mask is not None:
            scores = scores + mask
        return self.c_proj((scores.softmax(-1) @ v).transpose(1, 2).flatten(2))

    @staticmethod
    def rotate(x, cos, sin):
        a, b = x.unflatten(-1, (-1, 64, 2)).unbind(-1)
        x = torch.stack((a * cos - b * sin, a * sin + b * cos), -1).flatten(-2)
        return F.rms_norm(x, (128,)).transpose(1, 2)


class Block(nn.Module):
    def __init__(self, d, eps):
        super().__init__()
        self.norm_1 = nn.RMSNorm(d, eps=eps)
        self.norm_2 = nn.RMSNorm(d, eps=eps)
        self.hc_attn = Router(d)
        self.hc_mlp = Router(d)
        self.attn = Attention(d)
        self.mlp = nn.ModuleDict(dict(fc=nn.Linear(d, 4*d, bias=False), proj=nn.Linear(4*d, d, bias=False)))

    def forward(self, x, cos, sin, mask, cache, layer):
        u, r, b = self.hc_attn.read(x)
        x = r + b * self.attn(self.norm_1(u), cos, sin, mask, cache, layer).unsqueeze(-2)
        u, r, b = self.hc_mlp.read(x)
        mid = self.mlp.fc(self.norm_2(u)).relu().square() * 0.5
        return r + b * self.mlp.proj(mid).unsqueeze(-2)


class Injection(nn.Module):
    def __init__(self, d):
        super().__init__()
        self.dt_bias = nn.Parameter(torch.empty(d))
        self.A_log = nn.Parameter(torch.empty(d))
        self.B = nn.Parameter(torch.empty(d, d))

    def forward(self, p):
        dt = F.softplus(self.dt_bias)
        return (-dt * self.A_log.exp()).exp(), dt * (p @ self.B.T)


class Model(nn.Module):
    def __init__(self, config):
        super().__init__()
        c = SimpleNamespace(**config)
        self.config = c
        d = c.hidden_size
        c.head_dim = 128
        c.num_attention_heads = c.num_key_value_heads = d // c.head_dim
        c.num_hidden_layers = c.passes * c.stage_depth * (c.core_iterations + 2) + c.passes - 1
        c.norm_eps = config.get("norm_eps", 1e-5)
        self.base = nn.Module()
        self.base.register_buffer("freqs_cis", torch.empty(1, c.max_position_embeddings, 1, 64, 2))
        t = nn.ModuleDict(dict(wte=nn.Embedding(c.vocab_size, d), ln_prelude=nn.RMSNorm(d, eps=c.norm_eps),
                               adapter=Injection(d), C=nn.Linear(d, d, bias=False), ln_f=nn.RMSNorm(d, eps=c.norm_eps)))
        self.base.transformer = t
        for group in ("prelude", "core_block", "coda"):
            t[group] = nn.ModuleList(Block(d, c.norm_eps) for _ in range(c.stage_depth))
        self.base.lm_head = nn.Linear(d, c.vocab_size, bias=False)
        self.base.lm_head.weight = t.wte.weight
        self.U = nn.Linear(d, d, bias=False)
        self.G = nn.Linear(d, d, bias=False)

    def port_embed(self, ids):
        return self.base.transformer.wte(ids)

    def port_tables(self, pos):
        cos, sin = self.base.freqs_cis[0, pos].unbind(-1)
        # Position-indexed truncated normal samples keep initial states invariant
        # when a sequence is split across prefill and decode.
        d = self.config.hidden_size
        feature = torch.arange(d, device=pos.device)
        index = pos.unsqueeze(-1) * d + feature
        batch = torch.arange(pos.shape[0], device=pos.device)[:, None, None]
        limit = math.erf(3 / math.sqrt(2))
        states = []
        for p in range(self.config.passes):
            x = index + (batch * self.config.passes + p + 1) * self.config.max_position_embeddings * d
            x = ((x ^ (x >> 16)) * 0x45D9F3B) & 0xFFFFFFFF
            x = ((x ^ (x >> 16)) * 0x45D9F3B) & 0xFFFFFFFF
            x = (x ^ (x >> 16)) & 0xFFFFFF
            u = x.float() * (2.0 / 16777216) - 1
            states.append(torch.erfinv(u * limit) * math.sqrt(4 / (5 * d)))
        return cos, sin, pos, *states

    def port_run(self, h, mask, tables, cache):
        t = self.base.transformer
        cos, sin, pos, *states = tables
        eos = (h == t.wte.weight[self.config.eos_token_id]).all(-1)
        attention_layers = self.config.passes * self.config.stage_depth * (self.config.core_iterations + 2)
        layer = 0
        second = h
        for p, init in enumerate(states):
            if p:
                if cache is None:
                    previous = F.pad(out[:, :-1], (0, 0, 1, 0))
                    boundary = F.pad(eos[:, :-1], (1, 0), value=True)
                else:
                    # Store each pass's normalized output and EOS marker in a
                    # dedicated cache slot so both survive separate phase calls.
                    values = out.unflatten(-1, (-1, 128)).transpose(1, 2)
                    keys = eos[:, None, :, None].to(out.dtype).expand_as(values).contiguous()
                    keys, values = cache.update(keys, values.contiguous(), attention_layers + p - 1)
                    idx = (pos - 1).clamp_min(0)[:, None, :, None]
                    previous = values.gather(2, idx.expand(-1, values.shape[1], -1, 128)).transpose(1, 2).flatten(2)
                    boundary = (pos == 0) | keys[:, 0, :, 0].gather(1, idx[:, 0, :, 0]).ne(0)
                shape = (self.config.hidden_size,)
                eps = self.config.norm_eps
                gate = self.G(F.rms_norm(h, shape, eps=eps)).sigmoid()
                feedback = F.rms_norm(self.U(previous) * gate, shape, eps=eps)
                scale = (h.square().mean(-1, keepdim=True) + eps).sqrt()
                second = h + 0.3 * (feedback * scale).masked_fill(boundary.unsqueeze(-1), 0)
            z = torch.stack((h, second), -2)
            for block in t.prelude:
                z = block(z, cos, sin, mask, cache, layer)
                layer += 1
            decay, injection = t.adapter(t.ln_prelude(z))
            x = torch.stack((init, init), -2)
            for _ in range(self.config.core_iterations):
                x = x * decay + injection
                for block in t.core_block:
                    x = block(x, cos, sin, mask, cache, layer)
                    layer += 1
            x = t.C(x)
            for block in t.coda:
                x = block(x, cos, sin, mask, cache, layer)
                layer += 1
            result = x.sum(-2)
            if p + 1 < self.config.passes:
                out = self.port_norm()(result)
        return result

    def port_norm(self):
        return self.base.transformer.ln_f

    def port_head(self):
        return self.base.lm_head

    def forward(self, input_ids, use_cache=False):
        b, length = input_ids.shape
        if length > self.config.max_position_embeddings:
            raise ValueError("Input exceeds the checkpoint context length")
        pos = torch.arange(length, device=input_ids.device)
        h = self.port_embed(input_ids)
        mask = h.new_zeros((1, 1, length, length)).masked_fill(pos[None, :] > pos[:, None], float("-inf"))
        h = self.port_run(h, mask, self.port_tables(pos.expand(b, -1)), None)
        return self.port_head()(self.port_norm()(h))


def build(config: dict) -> nn.Module:
    return Model(config)
