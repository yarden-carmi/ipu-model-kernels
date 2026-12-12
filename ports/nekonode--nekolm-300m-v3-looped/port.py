"""Plain PyTorch NekoLM V3 Looped decoder."""
from types import SimpleNamespace

import torch
from torch import nn


TIED = {"lm_head.weight": "model.embed_tokens.weight"}


class RMSNorm(nn.Module):
    def __init__(self, c):
        super().__init__()
        self.weight = nn.Parameter(torch.ones(c.hidden_size))
        self.eps = c.rms_norm_eps

    def forward(self, x):
        y = x.float()
        y = y * torch.rsqrt(y.square().mean(dim=-1, keepdim=True) + self.eps)
        return self.weight * y.to(x.dtype)


def rotary(x, cos, sin):
    left, right = x.chunk(2, dim=-1)
    return x * cos + torch.cat((-right, left), dim=-1) * sin


class Attention(nn.Module):
    def __init__(self, c):
        super().__init__()
        h = c.hidden_size
        self.head_dim = c.head_dim
        self.repeats = c.num_attention_heads // c.num_key_value_heads
        self.scale = c.head_dim ** -0.5
        kv = c.num_key_value_heads * c.head_dim
        self.q_proj = nn.Linear(h, h, bias=False)
        self.k_proj = nn.Linear(h, kv, bias=False)
        self.v_proj = nn.Linear(h, kv, bias=False)
        self.o_proj = nn.Linear(h, h, bias=False)

    def forward(self, x, mask, tables, cache, idx):
        b, t, h = x.shape
        q = self.q_proj(x).reshape(b, t, -1, self.head_dim).transpose(1, 2)
        k = self.k_proj(x).reshape(b, t, -1, self.head_dim).transpose(1, 2)
        v = self.v_proj(x).reshape(b, t, -1, self.head_dim).transpose(1, 2)
        cos, sin = tables
        q = rotary(q, cos, sin)
        k = rotary(k, cos, sin)
        if cache is not None:
            k, v = cache.update(k, v, idx)
        k = k.repeat_interleave(self.repeats, dim=1)
        v = v.repeat_interleave(self.repeats, dim=1)
        scores = (q @ k.transpose(-1, -2)) * self.scale
        if mask is not None:
            scores = scores + mask
        y = scores.softmax(dim=-1) @ v
        return self.o_proj(y.transpose(1, 2).reshape(b, t, h))


class SwiGLU(nn.Module):
    def __init__(self, c):
        super().__init__()
        h, m = c.hidden_size, c.intermediate_size
        self.gate_proj = nn.Linear(h, m, bias=False)
        self.up_proj = nn.Linear(h, m, bias=False)
        self.down_proj = nn.Linear(m, h, bias=False)

    def forward(self, x):
        return self.down_proj(nn.functional.silu(self.gate_proj(x)) * self.up_proj(x))


class CrossPass(nn.Module):
    def __init__(self, c):
        super().__init__()
        h, rank = c.hidden_size, c.loop_gate_rank
        self.norm = RMSNorm(c)
        self.down = nn.Linear(h, rank, bias=False)
        self.up = nn.Linear(rank, h, bias=False)
        self.pass_scale = nn.Parameter(torch.ones(c.loop_count - 1, rank))
        self.pass_shift = nn.Parameter(torch.zeros(c.loop_count - 1, rank))

    def forward(self, previous, p):
        z = self.down(self.norm(previous))
        return self.up(nn.functional.silu(z * self.pass_scale[p] + self.pass_shift[p]))


class Block(nn.Module):
    def __init__(self, c, cross_pass):
        super().__init__()
        self.input_layernorm = RMSNorm(c)
        self.self_attn = Attention(c)
        self.post_attention_layernorm = RMSNorm(c)
        self.mlp = SwiGLU(c)
        if cross_pass:
            self.cross_attn_gate = CrossPass(c)
            self.cross_mlp_gate = CrossPass(c)

    def forward(self, h, mask, tables, cache, idx, previous=None, p=-1):
        x = self.input_layernorm(h)
        if previous is not None:
            x = x + self.cross_attn_gate(previous, p)
        h = h + self.self_attn(x, mask, tables, cache, idx)
        x = self.post_attention_layernorm(h)
        if previous is not None:
            x = x + self.cross_mlp_gate(previous, p)
        return h + self.mlp(x)


class Backbone(nn.Module):
    def __init__(self, c):
        super().__init__()
        self.embed_tokens = nn.Embedding(c.vocab_size, c.hidden_size)
        self.layers = nn.ModuleList(
            Block(c, c.loop_start <= i < c.loop_end and c.loop_count > 1)
            for i in range(c.num_hidden_layers)
        )
        self.norm = RMSNorm(c)
        extra = c.loop_count - 1
        self.loop_entry_norms = nn.ModuleList(RMSNorm(c) for _ in range(extra))
        self.loop_exit_norms = nn.ModuleList(RMSNorm(c) for _ in range(extra))
        self.loop_entry_alpha = nn.Parameter(torch.full((extra, c.hidden_size), 0.15))
        self.loop_exit_beta = nn.Parameter(torch.zeros(extra, c.hidden_size))


class Model(nn.Module):
    def __init__(self, config):
        super().__init__()
        c = SimpleNamespace(**config)
        self.model = Backbone(c)
        self.lm_head = nn.Linear(c.hidden_size, c.vocab_size, bias=False)
        if c.tie_word_embeddings:
            self.lm_head.weight = self.model.embed_tokens.weight
        c.num_hidden_layers += (c.loop_end - c.loop_start) * (c.loop_count - 1)
        self.config = c

    def port_embed(self, ids):
        return self.model.embed_tokens(ids)

    def port_tables(self, pos):
        c = self.config
        exponents = torch.arange(0, c.head_dim, 2, device=pos.device, dtype=torch.float32)
        inv = 1.0 / (c.rope_theta ** (exponents / c.head_dim))
        phase = pos.float().unsqueeze(-1) * inv
        phase = torch.cat((phase, phase), dim=-1).unsqueeze(1)
        return phase.cos(), phase.sin()

    def port_run(self, h, mask, tables, cache):
        c, m = self.config, self.model
        idx = 0
        for i in range(c.loop_start):
            h = m.layers[i](h, mask, tables, cache, idx)
            idx += 1

        prelude = h
        previous = [None] * (c.loop_end - c.loop_start)
        outputs = []
        for p in range(c.loop_count):
            h = prelude
            if p > 0:
                h = h + m.loop_entry_alpha[p - 1] * m.loop_entry_norms[p - 1](outputs[-1])
            current = []
            for offset, i in enumerate(range(c.loop_start, c.loop_end)):
                h = m.layers[i](h, mask, tables, cache, idx, previous[offset], p - 1)
                idx += 1
                current.append(h)
            previous = current
            outputs.append(h)

        h = outputs[0]
        base_scale = h.detach().float().square().mean(dim=-1, keepdim=True).sqrt().clamp(min=1.0).to(h.dtype)
        for p in range(c.loop_count - 1):
            h = h + m.loop_exit_beta[p].tanh() * (m.loop_exit_norms[p](outputs[p + 1]) * base_scale)

        for i in range(c.loop_end, len(m.layers)):
            h = m.layers[i](h, mask, tables, cache, idx)
            idx += 1
        return h

    def port_norm(self):
        return self.model.norm

    def port_head(self):
        return self.lm_head

    def forward(self, input_ids, use_cache=False):
        b, t = input_ids.shape
        positions = torch.arange(t, device=input_ids.device)
        tables = self.port_tables(positions.unsqueeze(0).expand(b, t))
        h = self.port_embed(input_ids)
        future = positions[None, :] > positions[:, None]
        mask = h.new_zeros((1, 1, t, t)).masked_fill(future, float("-inf"))
        return self.port_head()(self.port_norm()(self.port_run(h, mask, tables, None)))


def build(config: dict) -> nn.Module:
    return Model(config)
