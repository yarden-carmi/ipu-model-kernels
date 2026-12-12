"""Eager PyTorch inference for the Jeeves looped transformer."""
from types import SimpleNamespace

import torch
from torch import nn


class RMSNorm(nn.Module):
    def __init__(self, width, eps):
        super().__init__()
        self.weight = nn.Parameter(torch.ones(width))
        self.eps = eps

    def forward(self, x):
        return x * torch.rsqrt(x.square().mean(-1, keepdim=True) + self.eps) * self.weight


class FeedForward(nn.Module):
    def __init__(self, width, inner):
        super().__init__()
        self.gate_proj = nn.Linear(width, inner, bias=False)
        self.up_proj = nn.Linear(width, inner, bias=False)
        self.down_proj = nn.Linear(inner, width, bias=False)

    def forward(self, x):
        return self.down_proj(nn.functional.silu(self.gate_proj(x)) * self.up_proj(x))


def rotate(x, cos, sin):
    pairs = x.unflatten(-1, (-1, 2))
    a, b = pairs[..., 0], pairs[..., 1]
    return torch.stack((a * cos - b * sin, a * sin + b * cos), dim=-1).flatten(-2)


class Attention(nn.Module):
    def __init__(self, c):
        super().__init__()
        width = c['d_model']
        self.heads = c['n_heads']
        self.kv_heads = c['n_kv_heads']
        self.dim = c['head_dim']
        self.groups = self.heads // self.kv_heads
        self.scale = self.dim ** -0.5
        self.q_proj = nn.Linear(width, self.heads * self.dim, bias=False)
        self.k_proj = nn.Linear(width, self.kv_heads * self.dim, bias=False)
        self.v_proj = nn.Linear(width, self.kv_heads * self.dim, bias=False)
        self.o_proj = nn.Linear(self.heads * self.dim, width, bias=False)
        self.use_value_residual = c['use_value_residual']
        if self.use_value_residual:
            self.alpha_logit = nn.Parameter(torch.tensor(c['value_residual_alpha_init']))

    def repeat_kv(self, x):
        b, heads, t, d = x.shape
        return x.unsqueeze(2).expand(b, heads, self.groups, t, d).reshape(b, self.heads, t, d)

    def forward(self, x, mask, tables, cache, layer_idx, first_v):
        q = self.q_proj(x).unflatten(-1, (self.heads, self.dim)).transpose(1, 2)
        k = self.k_proj(x).unflatten(-1, (self.kv_heads, self.dim)).transpose(1, 2)
        raw_v = self.v_proj(x).unflatten(-1, (self.kv_heads, self.dim)).transpose(1, 2)
        v = raw_v
        if self.use_value_residual and first_v is not None:
            alpha = self.alpha_logit.sigmoid()
            v = (1.0 - alpha) * v + alpha * first_v

        q = rotate(q, *tables)
        k = rotate(k, *tables)
        if cache is not None:
            k, v = cache.update(k, v, layer_idx)
        scores = (q @ self.repeat_kv(k).transpose(-2, -1)) * self.scale
        if mask is not None:
            scores = scores + mask
        out = scores.softmax(dim=-1) @ self.repeat_kv(v)
        return self.o_proj(out.transpose(1, 2).flatten(-2)), raw_v


class Block(nn.Module):
    def __init__(self, c):
        super().__init__()
        self.attn_norm = RMSNorm(c['d_model'], c['norm_eps'])
        self.attention = Attention(c)
        self.ffn_norm = RMSNorm(c['d_model'], c['norm_eps'])
        self.ffn = FeedForward(c['d_model'], c['d_ff'])

    def forward(self, h, mask, tables, cache, layer_idx, first_v):
        out, raw_v = self.attention(self.attn_norm(h), mask, tables, cache, layer_idx, first_v)
        h = h + out
        return h + self.ffn(self.ffn_norm(h)), raw_v


class Model(nn.Module):
    def __init__(self, c):
        super().__init__()
        width, vocab = c['d_model'], c['vocab_size']
        self.loop_iters = c['n_loop_iters']
        self.inject = c['use_input_injection']
        self.rope_base = c['rope_base']
        split = c['loop_block_idx']
        self.config = SimpleNamespace(
            vocab_size=vocab,
            hidden_size=width,
            num_attention_heads=c['n_heads'],
            num_key_value_heads=c['n_kv_heads'],
            head_dim=c['head_dim'],
            max_position_embeddings=c['max_seq_len'],
            num_hidden_layers=c['n_layers'] - 1 + self.loop_iters,
        )
        self.tok_emb = nn.Embedding(vocab, width)
        self.early_layers = nn.ModuleList(Block(c) for _ in range(split))
        self.loop_block = Block(c)
        self.late_layers = nn.ModuleList(Block(c) for _ in range(c['n_layers'] - split - 1))
        self.norm = RMSNorm(width, c['norm_eps'])
        # Both weights are present in the checkpoint, so load them independently.
        self.lm_head = nn.Linear(width, vocab, bias=False)

    def port_embed(self, ids):
        return self.tok_emb(ids)

    def port_tables(self, pos):
        dim = self.config.head_dim
        steps = torch.arange(0, dim, 2, device=pos.device, dtype=torch.float32)
        inv_freq = 1.0 / (self.rope_base ** (steps / dim))
        angles = (pos.float().unsqueeze(-1) * inv_freq).unsqueeze(1)
        return angles.cos(), angles.sin()

    def port_run(self, h, mask, tables, cache):
        first_v = None
        layer_idx = 0
        for block in self.early_layers:
            h, raw_v = block(h, mask, tables, cache, layer_idx, first_v)
            if layer_idx == 0:
                first_v = raw_v
            layer_idx += 1

        loop_input = h
        for iteration in range(self.loop_iters):
            h, _ = self.loop_block(h, mask, tables, cache, layer_idx, first_v)
            layer_idx += 1
            if self.inject and iteration + 1 < self.loop_iters:
                h = h + loop_input

        for block in self.late_layers:
            h, _ = block(h, mask, tables, cache, layer_idx, first_v)
            layer_idx += 1
        return h

    def port_norm(self):
        return self.norm

    def port_head(self):
        return self.lm_head

    def forward(self, input_ids, use_cache=False):
        b, t = input_ids.shape
        pos = torch.arange(t, device=input_ids.device).expand(b, t)
        h = self.port_embed(input_ids)
        mask = h.new_full((1, 1, t, t), float('-inf')).triu(diagonal=1)
        return self.port_head()(self.port_norm()(self.port_run(h, mask, self.port_tables(pos), None)))


def build(config: dict) -> nn.Module:
    return Model(config)
