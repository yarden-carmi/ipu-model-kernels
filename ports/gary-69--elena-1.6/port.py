from types import SimpleNamespace

import torch
from torch import nn
from torch.nn import functional as F


def rotate(x, cos, sin):
    even, odd = x[..., ::2], x[..., 1::2]
    return torch.stack((even * cos - odd * sin, even * sin + odd * cos), -1).flatten(-2)


class Block(nn.Module):
    def __init__(self, c):
        super().__init__()
        self.n1 = nn.RMSNorm(c.d)
        self.n2 = nn.RMSNorm(c.d)
        self.qkv = nn.Linear(c.d, 3 * c.d, bias=False)
        self.proj = nn.Linear(c.d, c.d, bias=False)
        self.gate_up = nn.Linear(c.d, 2 * c.ffn, bias=False)
        self.out = nn.Linear(c.ffn, c.d, bias=False)
        self.heads = c.n_head
        self.head_dim = c.head_dim
        self.scale = c.head_dim ** -0.5

    def forward(self, x, mask, tables, cache, layer_idx):
        batch, steps, width = x.shape
        q, k, v = self.qkv(self.n1(x)).split(width, dim=-1)
        q, k, v = (t.reshape(batch, steps, self.heads, self.head_dim).transpose(1, 2)
                   for t in (q, k, v))
        cos, sin = tables
        q, k = rotate(q, cos, sin), rotate(k, cos, sin)
        if cache is not None:
            k, v = cache.update(k, v, layer_idx)
        scores = (q @ k.transpose(-1, -2)) * self.scale
        if mask is not None:
            scores = scores + mask
        y = scores.softmax(dim=-1) @ v
        x = x + self.proj(y.transpose(1, 2).reshape(batch, steps, width))
        gate, up = self.gate_up(self.n2(x)).chunk(2, dim=-1)
        return x + self.out(F.silu(gate) * up)


class Head(nn.Module):
    def __init__(self, outp, tok):
        super().__init__()
        self.outp = outp
        self.tok = tok

    def forward(self, x):
        return self.outp(x) @ self.tok.weight.t()


class Elena(nn.Module):
    def __init__(self, config):
        super().__init__()
        self.config = c = SimpleNamespace(**config)
        c.hidden_size = c.d
        c.num_attention_heads = c.num_key_value_heads = c.n_head
        c.head_dim = c.d // c.n_head
        c.num_hidden_layers = c.n_blocks * c.n_loops
        self.tok = nn.Embedding(c.vocab_size, c.emb)
        self.inp = nn.Linear(c.emb, c.d, bias=False)
        self.outp = nn.Linear(c.d, c.emb, bias=False)
        self.blocks = nn.ModuleList(Block(c) for _ in range(c.n_blocks))
        self.loop_emb = nn.Parameter(torch.zeros(c.n_loops, c.d))
        self.inject = nn.Parameter(torch.zeros(c.n_loops))
        self.norm = nn.RMSNorm(c.d)

    def port_embed(self, ids):
        return self.inp(self.tok(ids))

    def port_tables(self, pos):
        dim = self.config.head_dim
        powers = torch.arange(0, dim, 2, device=pos.device, dtype=torch.float32) / dim
        freq = 1.0 / (self.config.rope_theta ** powers)
        angle = pos.float()[..., None] * freq
        return angle.cos()[:, None], angle.sin()[:, None]

    def port_run(self, h, mask, tables, cache):
        original = h
        layer_idx = 0
        for i in range(self.config.n_loops):
            h = h + self.loop_emb[i] + self.inject[i] * original
            for block in self.blocks:
                h = block(h, mask, tables, cache, layer_idx)
                layer_idx += 1
        return h

    def port_norm(self):
        return self.norm

    def port_head(self):
        return Head(self.outp, self.tok)

    def forward(self, input_ids, use_cache=False):
        batch, steps = input_ids.shape
        h = self.port_embed(input_ids)
        positions = torch.arange(steps, device=input_ids.device)
        future = positions[None, :] > positions[:, None]
        mask = h.new_zeros((1, 1, steps, steps)).masked_fill(future, float('-inf'))
        tables = self.port_tables(positions[None].expand(batch, steps))
        return self.port_head()(self.port_norm()(self.port_run(h, mask, tables, None)))


def build(config: dict) -> nn.Module:
    return Elena(config).float()
