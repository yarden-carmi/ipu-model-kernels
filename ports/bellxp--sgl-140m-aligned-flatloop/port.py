import torch
from torch import nn
from types import SimpleNamespace


TIED = {"lm_head.weight": "model.embed.weight"}


def rms(x, eps):
    return x * torch.rsqrt(x.square().mean(dim=-1, keepdim=True) + eps)


class Norm(nn.Module):
    def __init__(self, c, affine):
        super().__init__()
        self.eps = c.rms_norm_eps
        self.weight = nn.Parameter(torch.ones(c.hidden_size)) if affine else None

    def forward(self, x):
        x = rms(x, self.eps)
        return x if self.weight is None else x * self.weight


def rotate(x, cos, sin):
    a, b = x.chunk(2, dim=-1)
    return x * cos + torch.cat((-b, a), dim=-1) * sin


class Attention(nn.Module):
    def __init__(self, c, has_values):
        super().__init__()
        self.heads = c.num_attention_heads
        self.kv_heads = c.num_key_value_heads
        self.dim = c.head_dim
        self.eps = c.rms_norm_eps
        self.qk_norm = c.qk_norm
        self.channels = c.value_residual_gate_channels
        q_width = self.heads * self.dim
        kv_width = self.kv_heads * self.dim
        self.q_proj = nn.Linear(c.hidden_size, q_width, bias=c.attn_bias)
        self.k_proj = nn.Linear(c.hidden_size, kv_width, bias=c.attn_bias)
        self.v_proj = nn.Linear(c.hidden_size, kv_width, bias=c.attn_bias)
        self.o_proj = nn.Linear(q_width, c.hidden_size, bias=c.attn_bias)
        self.ve_embed = nn.Embedding(c.vocab_size, kv_width) if has_values else None
        self.ve_gate = nn.Linear(self.channels, self.kv_heads, bias=False) if has_values else None

    def forward(self, h, mask, cos, sin, values, cache, layer_idx):
        b, t, _ = h.shape
        q = self.q_proj(h).reshape(b, t, self.heads, self.dim).transpose(1, 2)
        k = self.k_proj(h).reshape(b, t, self.kv_heads, self.dim).transpose(1, 2)
        v = self.v_proj(h).reshape(b, t, self.kv_heads, self.dim).transpose(1, 2)
        if self.ve_gate is not None:
            gate = 2.0 * torch.sigmoid(self.ve_gate(h[..., :self.channels]))
            v = v + gate.transpose(1, 2).unsqueeze(-1) * values
        q, k = rotate(q, cos, sin), rotate(k, cos, sin)
        if self.qk_norm:
            q, k = rms(q, self.eps), rms(k, self.eps)
        if cache is not None:
            k, v = cache.update(k, v, layer_idx)
        if self.heads != self.kv_heads:
            repeats = self.heads // self.kv_heads
            k = k.repeat_interleave(repeats, dim=1)
            v = v.repeat_interleave(repeats, dim=1)
        scores = (q @ k.transpose(-2, -1)) * (self.dim ** -0.5)
        if mask is not None:
            scores = scores + mask
        out = scores.softmax(dim=-1) @ v
        return self.o_proj(out.transpose(1, 2).reshape(b, t, self.heads * self.dim))


class MLP(nn.Module):
    def __init__(self, c):
        super().__init__()
        self.up_proj = nn.Linear(c.hidden_size, c.intermediate_size, bias=c.attn_bias)
        self.down_proj = nn.Linear(c.intermediate_size, c.hidden_size, bias=c.attn_bias)

    def forward(self, h):
        return self.down_proj(self.up_proj(h).relu().square())


class Block(nn.Module):
    def __init__(self, c, has_values):
        super().__init__()
        self.attn = Attention(c, has_values)
        self.mlp = MLP(c)
        self.attn_in_norm = Norm(c, c.rms_norm_affine)
        self.mlp_in_norm = Norm(c, c.rms_norm_affine)

    def forward(self, h, mask, cos, sin, values, cache, layer_idx):
        h = h + self.attn(self.attn_in_norm(h), mask, cos, sin, values, cache, layer_idx)
        return h + self.mlp(self.mlp_in_norm(h))


class Core(nn.Module):
    def __init__(self, c):
        super().__init__()
        self.embed = nn.Embedding(c.vocab_size, c.hidden_size)
        self.emb_norm = Norm(c, c.emb_norm_affine) if c.emb_norm else nn.Identity()
        self.final_norm = Norm(c, c.final_norm_affine) if c.final_norm else nn.Identity()
        self.blocks = nn.ModuleList([
            Block(c, c.value_residual and (c.num_hidden_layers - 1 - i) % 2 == 0)
            for i in range(c.num_hidden_layers)
        ])
        self.bypass_alpha = nn.Parameter(torch.tensor(c.bypass_alpha_init)) if c.bypass else None


class Port(nn.Module):
    def __init__(self, config):
        super().__init__()
        c = SimpleNamespace(**config)
        self.model = Core(c)
        self.lm_head = nn.Linear(c.hidden_size, c.vocab_size, bias=False)
        self.lm_head.weight = self.model.embed.weight
        c.num_hidden_layers *= c.loop_times
        self.config = c

    def port_embed(self, ids):
        # Carry the token-dependent value inputs across the phase boundary
        # beside the anchor; they are not part of the residual stream.
        anchor = self.model.emb_norm(self.model.embed(ids))
        values = tuple(block.attn.ve_embed(ids) for block in self.model.blocks
                       if block.attn.ve_embed is not None)
        return torch.cat((anchor,) + values, dim=-1)

    def port_tables(self, pos):
        c = self.config
        freq = 1.0 / (c.rope_theta ** (
            torch.arange(0, c.head_dim, 2, device=pos.device, dtype=torch.float32) / c.head_dim
        ))
        angles = pos[..., None].float() * freq
        angles = torch.cat((angles, angles), dim=-1)
        return (angles.cos().unsqueeze(1), angles.sin().unsqueeze(1))

    def port_run(self, h, mask, tables, cache):
        cos, sin = tables
        c = self.config
        h, value_stream = h[..., :c.hidden_size], h[..., c.hidden_size:]
        width = c.num_key_value_heads * c.head_dim
        anchor = h
        layer_idx = 0
        for pass_idx in range(self.config.loop_times):
            value_idx = 0
            for block in self.model.blocks:
                values = None
                if block.attn.ve_gate is not None:
                    values = value_stream[..., value_idx:value_idx + width]
                    values = values.unflatten(-1, (c.num_key_value_heads, c.head_dim)).transpose(1, 2)
                    value_idx += width
                h = block(h, mask, cos, sin, values, cache, layer_idx)
                layer_idx += 1
            if pass_idx + 1 < self.config.loop_times:
                h = self.model.final_norm(h)
                if self.model.bypass_alpha is not None:
                    alpha = self.model.bypass_alpha.clamp(0.0, 1.0)
                    h = self.model.emb_norm(alpha * anchor + (1.0 - alpha) * h)
        return h

    def port_norm(self):
        return self.model.final_norm

    def port_head(self):
        return self.lm_head

    def forward(self, input_ids, use_cache=False):
        h = self.port_embed(input_ids)
        pos = torch.arange(input_ids.shape[1], device=input_ids.device)
        tables = self.port_tables(pos.unsqueeze(0).expand_as(input_ids))
        future = pos[None, :] > pos[:, None]
        mask = h.new_zeros(future.shape).masked_fill(future, float("-inf"))[None, None]
        return self.port_head()(self.port_norm()(self.port_run(h, mask, tables, None)))


def build(config: dict) -> nn.Module:
    return Port(config)
