from types import SimpleNamespace

import torch
from torch import nn
from torch.nn import functional as F


TIED = {"lm_head.weight": "model.embed_tokens.weight"}


def linear(n, m):
    return nn.Linear(n, m, bias=False, dtype=torch.float32)


class RMSNorm(nn.Module):
    def __init__(self, n, eps):
        super().__init__()
        self.weight = nn.Parameter(torch.ones(n, dtype=torch.float32))
        self.eps = eps

    def forward(self, x):
        return x * torch.rsqrt(x.square().mean(-1, keepdim=True) + self.eps) * self.weight


def rotary(x, cos, sin):
    a, b = x.chunk(2, dim=-1)
    return x * cos + torch.cat((-b, a), dim=-1) * sin


class Attention(nn.Module):
    def __init__(self, c):
        super().__init__()
        self.nq, self.nkv, self.d = c.num_attention_heads, c.num_key_value_heads, c.head_dim
        self.q_proj = linear(c.hidden_size, self.nq * self.d)
        self.k_proj = linear(c.hidden_size, self.nkv * self.d)
        self.v_proj = linear(c.hidden_size, self.nkv * self.d)
        self.o_proj = linear(self.nq * self.d, c.hidden_size)
        self.q_norm = RMSNorm(self.d, c.rms_norm_eps) if c.use_qk_norm else nn.Identity()
        self.k_norm = RMSNorm(self.d, c.rms_norm_eps) if c.use_qk_norm else nn.Identity()

    def forward(self, x, mask, cos, sin, cache, layer):
        b, t, _ = x.shape
        q = self.q_proj(x).reshape(b, t, self.nq, self.d).transpose(1, 2)
        k = self.k_proj(x).reshape(b, t, self.nkv, self.d).transpose(1, 2)
        v = self.v_proj(x).reshape(b, t, self.nkv, self.d).transpose(1, 2)
        q = rotary(self.q_norm(q), cos, sin)
        k = rotary(self.k_norm(k), cos, sin)
        if cache is not None:
            k, v = cache.update(k, v, layer)
        groups = self.nq // self.nkv
        k = k.repeat_interleave(groups, dim=1)
        v = v.repeat_interleave(groups, dim=1)
        scores = (q @ k.transpose(-1, -2)) * (self.d ** -0.5)
        if mask is not None:
            scores = scores + mask
        y = scores.softmax(dim=-1) @ v
        return self.o_proj(y.transpose(1, 2).reshape(b, t, self.nq * self.d))


class MLP(nn.Module):
    def __init__(self, c):
        super().__init__()
        n, m = c.hidden_size, c.intermediate_size
        self.gate_proj = linear(n, m)
        self.up_proj = linear(n, m)
        self.down_proj = linear(m, n)

    def forward(self, x):
        return self.down_proj(F.silu(self.gate_proj(x)) * self.up_proj(x))


class Block(nn.Module):
    def __init__(self, c, loops=1):
        super().__init__()
        n = c.hidden_size
        self.attn_norm = RMSNorm(n, c.rms_norm_eps)
        self.mlp_norm = RMSNorm(n, c.rms_norm_eps)
        self.attn = Attention(c)
        self.mlp = MLP(c)
        self.attn_loop_scale = self.mlp_loop_scale = None
        if loops > 1 and c.use_loop_specific_norm_scale:
            self.attn_loop_scale = nn.Parameter(torch.zeros(loops, n, dtype=torch.float32))
            self.mlp_loop_scale = nn.Parameter(torch.zeros(loops, n, dtype=torch.float32))

    def forward(self, x, mask, cos, sin, cache, layer, loop=0):
        a = self.attn_norm(x)
        if self.attn_loop_scale is not None:
            a = a * (1 + self.attn_loop_scale[loop])
        x = x + self.attn(a, mask, cos, sin, cache, layer)
        m = self.mlp_norm(x)
        if self.mlp_loop_scale is not None:
            m = m * (1 + self.mlp_loop_scale[loop])
        return x + self.mlp(m)


class Engram(nn.Module):
    def __init__(self, c):
        super().__init__()
        self.orders = tuple(c.engram_ngram_orders)
        self.per_order = c.engram_num_heads_per_order
        self.slots = c.engram_table_size_per_head
        heads = len(self.orders) * self.per_order
        self.register_buffer("canonical_map", torch.arange(c.vocab_size))
        self.register_buffer("hash_multipliers", torch.ones(heads, max(self.orders), dtype=torch.long))
        self.register_buffer("head_offsets", torch.arange(heads) * self.slots)
        self.table = nn.Module()
        self.table.weight = nn.Parameter(torch.empty(heads * self.slots, c.engram_head_dim, dtype=torch.float32))
        n = c.hidden_size
        self.key_proj = linear(heads * c.engram_head_dim, n)
        self.val_proj = linear(heads * c.engram_head_dim, n)
        self.h_norm = RMSNorm(n, c.rms_norm_eps)
        self.k_norm = RMSNorm(n, c.rms_norm_eps)
        self.v_norm = RMSNorm(n, c.rms_norm_eps)
        self.scale = n ** -0.5
        k, d = c.engram_conv_kernel_size, c.engram_conv_dilation
        self.pad = (k - 1) * d
        self.conv = nn.Conv1d(n, n, k, dilation=d, groups=n, bias=False, dtype=torch.float32)
        self.history = None

    def lookup(self, ids, length):
        ids = torch.where(ids >= 0, self.canonical_map[ids.clamp_min(0)] + 1, 0)
        # Zero in the shifted views denotes a missing token, not token ID zero.
        padded = F.pad(ids, (max(self.orders) - 1, 0))
        hashes = []
        for i, order in enumerate(self.orders):
            start = i * self.per_order
            mult = self.hash_multipliers[start:start + self.per_order]
            h = ids.unsqueeze(-1) * mult[:, 0]
            for lag in range(1, order):
                prev = padded[:, max(self.orders) - 1 - lag:padded.shape[1] - lag]
                h = h ^ (prev.unsqueeze(-1) * mult[:, lag])
            hashes.append(h & 0x7FFFFFFFFFFFFFFF)
        indices = torch.cat(hashes, dim=-1).remainder(self.slots) + self.head_offsets
        return F.embedding(indices[:, -length:], self.table.weight).flatten(-2)

    def forward(self, x, ids, pos, cache):
        t = x.shape[1]
        history = self.history if cache is not None and t == 1 else None
        current_ids = ids[:, -t:]
        if history is not None:
            id_bank, conv_bank = history
            n = max(self.orders) - 1
            ip = pos - torch.arange(n, 0, -1, device=pos.device)
            cp = pos - torch.arange(self.pad, 0, -1, device=pos.device)
            past_ids = id_bank.gather(1, ip.clamp(0, id_bank.shape[1] - 1))
            past_ids = torch.where(ip >= 0, past_ids, -1)
            past_conv = conv_bank.gather(2, cp.clamp(0, conv_bank.shape[-1] - 1).unsqueeze(1).expand(-1, x.shape[-1], -1))
            past_conv = torch.where(cp.unsqueeze(1) >= 0, past_conv, 0)
            lookup_ids = ids if ids.shape[1] > t else torch.cat((past_ids, current_ids), dim=1)
        else:
            past_conv = None
            lookup_ids = ids
        e = self.lookup(lookup_ids, t)
        gate = (self.h_norm(x) * self.k_norm(self.key_proj(e))).sum(-1, keepdim=True)
        v = (gate * self.scale).sigmoid() * self.val_proj(e)
        conv = self.v_norm(v).transpose(1, 2)
        if cache is not None:
            if history is None:
                self.history = (current_ids, conv)
            else:
                # Keep the previous positions, and make room for the next decode token.
                id_bank = F.pad(id_bank, (0, 1), value=-1).scatter(1, pos, current_ids)
                conv_bank = F.pad(conv_bank, (0, 1)).scatter(2, pos.unsqueeze(1).expand(-1, x.shape[-1], -1), conv)
                self.history = (id_bank, conv_bank)
        if past_conv is not None:
            conv = torch.cat((past_conv, conv), dim=-1)
        conv = F.pad(conv, (max(0, self.pad + t - conv.shape[-1]), 0))
        return x + F.silu(self.conv(conv)).transpose(1, 2) + v


class Model(nn.Module):
    def __init__(self, config):
        super().__init__()
        c = self.config = SimpleNamespace(**config)
        c.num_hidden_layers = c.num_prelude_layers + c.num_core_layers * c.num_loops + c.num_coda_layers
        m = self.model = nn.Module()
        n = c.hidden_size
        m.embed_tokens = nn.Embedding(c.vocab_size, n, dtype=torch.float32)
        m.prelude = nn.ModuleList(Block(c) for _ in range(c.num_prelude_layers))
        m.core = nn.ModuleList(Block(c, c.num_loops) for _ in range(c.num_core_layers))
        m.coda = nn.ModuleList(Block(c) for _ in range(c.num_coda_layers))
        m.engram = Engram(c) if c.engram_enabled else None
        m.loop_inj_scales = None
        if c.num_loops > 1 and c.loop_input_injection == "gated_add":
            m.loop_inj_norm = RMSNorm(n, c.rms_norm_eps)
            m.loop_inj_proj = linear(n, n)
            m.loop_inj_scales = nn.Parameter(torch.full((c.num_loops - 1, n), c.loop_injection_init, dtype=torch.float32))
        m.final_norm = RMSNorm(n, c.rms_norm_eps)
        self.lm_head = linear(n, c.vocab_size)
        if c.tie_word_embeddings:
            self.lm_head.weight = m.embed_tokens.weight
        self._embed_ids = None

    def port_embed(self, ids):
        self._embed_ids = ids
        return self.model.embed_tokens(ids)

    def port_tables(self, pos):
        d = self.config.head_dim
        inv = 1 / self.config.rope_theta ** (torch.arange(0, d, 2, device=pos.device, dtype=torch.float32) / d)
        angles = pos.float().unsqueeze(-1) * inv
        angles = torch.cat((angles, angles), dim=-1).unsqueeze(1)
        # The home-side embedding call supplies token IDs for the Engram lookup.
        return angles.cos(), angles.sin(), self._embed_ids, pos

    def port_run(self, h, mask, tables, cache):
        cos, sin, ids, pos = tables
        m, c = self.model, self.config
        layer = 0
        for i, block in enumerate(m.prelude):
            h = block(h, mask, cos, sin, cache, layer)
            layer += 1
            if m.engram is not None and i == c.engram_insert_after_prelude_layer:
                h = m.engram(h, ids, pos, cache)
        anchor = None if m.loop_inj_scales is None else m.loop_inj_proj(m.loop_inj_norm(h))
        for loop in range(c.num_loops):
            if loop > 0 and anchor is not None:
                h = h + m.loop_inj_scales[loop - 1] * anchor
            for i, block in enumerate(m.core):
                h = block(h, mask, cos, sin, cache, layer, loop)
                layer += 1
                if m.engram is not None and not m.prelude and loop == 0 and i == c.engram_insert_after_prelude_layer:
                    h = m.engram(h, ids, pos, cache)
        for block in m.coda:
            h = block(h, mask, cos, sin, cache, layer)
            layer += 1
        return h

    def port_norm(self):
        return self.model.final_norm

    def port_head(self):
        return self.lm_head

    def forward(self, input_ids, use_cache=False):
        h = self.port_embed(input_ids)
        pos = torch.arange(input_ids.shape[1], device=input_ids.device)
        mask = h.new_zeros(pos.numel(), pos.numel()).masked_fill(pos[None, :] > pos[:, None], -torch.inf)
        tables = self.port_tables(pos.expand_as(input_ids))
        return self.port_head()(self.port_norm()(self.port_run(h, mask[None, None], tables, None)))


def build(config: dict) -> nn.Module:
    return Model(config)
