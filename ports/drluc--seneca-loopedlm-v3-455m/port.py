from types import SimpleNamespace

import torch
from torch import nn
from torch.nn import functional as F


class RMSNorm(nn.Module):
    def __init__(self, width):
        super().__init__()
        self.weight = nn.Parameter(torch.ones(width))

    def forward(self, x):
        xf = x.float()
        scale = xf.square().mean(-1, keepdim=True).add(1e-6).rsqrt()
        return (xf * scale).to(x.dtype) * self.weight


def rotary(x, cos, sin):
    a, b = x.chunk(2, dim=-1)
    return torch.cat((a * cos - b * sin, b * cos + a * sin), dim=-1)


class Block(nn.Module):
    def __init__(self, cfg):
        super().__init__()
        w, d = cfg.d_model, cfg.head_dim
        self.head_dim = d
        self.heads = cfg.n_heads
        self.kv_heads = cfg.n_kv_heads
        self.norm1 = RMSNorm(w)
        self.norm2 = RMSNorm(w)
        self.q_norm = RMSNorm(d)
        self.k_norm = RMSNorm(d)
        self.qkv = nn.Linear(w, (self.heads + 2 * self.kv_heads) * d, bias=False)
        self.proj = nn.Linear(w, w, bias=False)
        self.gate = nn.Linear(w, cfg.d_ff, bias=False)
        self.up = nn.Linear(w, cfg.d_ff, bias=False)
        self.down = nn.Linear(cfg.d_ff, w, bias=False)

    def forward(self, x, mask, tables, cache, layer_idx):
        b, t, w = x.shape
        packed = self.qkv(self.norm1(x)).reshape(b, t, -1, self.head_dim).transpose(1, 2)
        q, k, v = packed.split((self.heads, self.kv_heads, self.kv_heads), dim=1)
        cos, sin = tables
        q = rotary(self.q_norm(q), cos, sin)
        k = rotary(self.k_norm(k), cos, sin)
        if cache is not None:
            k, v = cache.update(k, v, layer_idx)
        if self.heads != self.kv_heads:
            repeats = self.heads // self.kv_heads
            k = k.repeat_interleave(repeats, dim=1)
            v = v.repeat_interleave(repeats, dim=1)
        scores = (q @ k.transpose(-1, -2)) * (self.head_dim ** -0.5)
        if mask is not None:
            scores = scores + mask
        attn = scores.softmax(dim=-1) @ v
        x = x + self.proj(attn.transpose(1, 2).reshape(b, t, w))
        h = self.norm2(x)
        return x + self.down(F.silu(self.gate(h)) * self.up(h))


class TiedHead(nn.Module):
    def __init__(self, weight):
        super().__init__()
        self.weight = weight

    def forward(self, x):
        return F.linear(x, self.weight)


class LoopedLM(nn.Module):
    def __init__(self, config):
        super().__init__()
        cfg = SimpleNamespace(**config)
        cfg.hidden_size = cfg.d_model
        cfg.num_attention_heads = cfg.n_heads
        cfg.num_key_value_heads = cfg.n_kv_heads
        cfg.head_dim = cfg.d_model // cfg.n_heads
        cfg.max_position_embeddings = cfg.context
        cfg.num_hidden_layers = cfg.n_entry + cfg.n_core * cfg.n_loops + cfg.n_exit
        self.config = cfg
        self.emb = nn.Embedding(cfg.vocab_size, cfg.d_model)
        self.entry_blocks = nn.ModuleList(Block(cfg) for _ in range(cfg.n_entry))
        self.core_blocks = nn.ModuleList(Block(cfg) for _ in range(cfg.n_core))
        self.exit_blocks = nn.ModuleList(Block(cfg) for _ in range(cfg.n_exit))
        self.loop_emb = nn.Parameter(torch.zeros(cfg.max_loops, 1, 1, cfg.d_model))
        self.loop_alpha = nn.Parameter(torch.full((cfg.max_loops,), 0.8))
        self.loop_norm = RMSNorm(cfg.d_model)
        self.norm = RMSNorm(cfg.d_model)

    def port_embed(self, ids):
        return self.emb(ids)

    def port_tables(self, pos):
        d = self.config.head_dim
        steps = torch.arange(0, d, 2, dtype=torch.float32, device=pos.device)
        inv = 1.0 / (self.config.rope_base ** (steps / d))
        freqs = pos[:, None, :, None].float() * inv
        return freqs.cos(), freqs.sin()

    def port_run(self, h, mask, tables, cache):
        layer_idx = 0
        for block in self.entry_blocks:
            h = block(h, mask, tables, cache, layer_idx)
            layer_idx += 1
        anchor = h
        for i in range(self.config.n_loops):
            step_in = self.loop_norm(h) + self.loop_emb[i]
            if i > 0:
                step_in = step_in + 0.15 * anchor
            y = step_in
            for block in self.core_blocks:
                y = block(y, mask, tables, cache, layer_idx)
                layer_idx += 1
            h = h + self.loop_alpha[i].sigmoid() * (y - step_in)
        for block in self.exit_blocks:
            h = block(h, mask, tables, cache, layer_idx)
            layer_idx += 1
        return h

    def port_norm(self):
        return self.norm

    def port_head(self):
        # A view of the shared parameter, without a second checkpoint key.
        return TiedHead(self.emb.weight)

    def forward(self, input_ids, use_cache=False):
        b, t = input_ids.shape
        positions = torch.arange(t, device=input_ids.device)
        future = positions[None, :] > positions[:, None]
        mask = torch.zeros((1, 1, t, t), device=input_ids.device, dtype=torch.float32)
        mask = mask.masked_fill(future, float('-inf'))
        tables = self.port_tables(positions[None, :].expand(b, t))
        h = self.port_run(self.port_embed(input_ids), mask, tables, None)
        return self.port_head()(self.port_norm()(h))


def build(config: dict) -> nn.Module:
    return LoopedLM(config)
