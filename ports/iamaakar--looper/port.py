import torch
from torch import nn
from torch.nn import functional as F
from types import SimpleNamespace


TIED = {"lm_head.weight": "model.lm.embed_tokens.weight"}


class Norm(nn.Module):
    def __init__(self, size, eps):
        super().__init__()
        self.weight = nn.Parameter(torch.ones(size))
        self.eps = eps

    def forward(self, x):
        return (x * torch.rsqrt(x.square().mean(-1, keepdim=True) + self.eps)) * self.weight


class LoRA(nn.Module):
    def __init__(self, base, c):
        super().__init__()
        self.base = base
        r = c.loop_lora_rank
        self.scale = c.loop_lora_alpha / r
        self.lora_A = nn.ParameterList(nn.Parameter(torch.zeros(r, base.in_features))
                                       for _ in range(c.loop_num_passes - 1))
        self.lora_B = nn.ParameterList(nn.Parameter(torch.zeros(base.out_features, r))
                                       for _ in range(c.loop_num_passes - 1))

    def forward(self, x, p):
        y = self.base(x)
        if p:
            y = y + self.scale * F.linear(F.linear(x, self.lora_A[p - 1]), self.lora_B[p - 1])
        return y


def projection(c, name, n, m, core, bias=False):
    base = nn.Linear(n, m, bias=bias)
    if core and c.loop_num_passes > 1 and name in c.loop_lora_targets:
        return LoRA(base, c)
    return base


def project(module, x, p):
    return module(x, p) if isinstance(module, LoRA) else module(x)


class FeedForward(nn.Module):
    def __init__(self, c, core):
        super().__init__()
        d, m = c.hidden_size, c.intermediate_size
        self.w1 = projection(c, 'w1', d, m, core)
        self.w2 = projection(c, 'w2', m, d, core)
        self.w3 = projection(c, 'w3', d, m, core)

    def forward(self, x, p):
        return project(self.w2, F.silu(project(self.w1, x, p)) * project(self.w3, x, p), p)


def rotate(x, cos, sin):
    n = cos.shape[-1]
    a, b = x[..., :n].chunk(2, dim=-1)
    rotated = torch.cat((-b, a), dim=-1)
    return torch.cat((x[..., :n] * cos + rotated * sin, x[..., n:]), dim=-1)


class Attention(nn.Module):
    def __init__(self, c, core, kind):
        super().__init__()
        self.window = c.sliding_window if kind == 'sliding_attention' else None
        self.heads, self.kv, self.dim = c.num_attention_heads, c.num_key_value_heads, c.head_dim
        d, q, k = c.hidden_size, self.heads * self.dim, self.kv * self.dim
        self.q_proj = projection(c, 'q_proj', d, q, core, c.attention_bias)
        self.k_proj = projection(c, 'k_proj', d, k, core, c.attention_bias)
        self.v_proj = projection(c, 'v_proj', d, k, core, c.attention_bias)
        self.o_proj = projection(c, 'o_proj', q, d, core, c.attention_bias)
        self.g_proj = nn.Linear(d, self.heads, bias=False) if c.use_attention_gate else None
        self.q_norm = Norm(self.dim, c.norm_eps)
        self.k_norm = Norm(self.dim, c.norm_eps)

    def forward(self, x, p, mask, tables, cache, slot):
        b, t, _ = x.shape
        q = project(self.q_proj, x, p).reshape(b, t, self.heads, self.dim).transpose(1, 2)
        k = project(self.k_proj, x, p).reshape(b, t, self.kv, self.dim).transpose(1, 2)
        v = project(self.v_proj, x, p).reshape(b, t, self.kv, self.dim).transpose(1, 2)
        cos, sin = tables[2:4] if self.window is not None else tables[:2]
        q = rotate(self.q_norm(q), cos, sin)
        k = rotate(self.k_norm(k), cos, sin)
        if cache is not None:
            k, v = cache.update(k, v, slot)
        k = k.repeat_interleave(self.heads // self.kv, dim=1)
        v = v.repeat_interleave(self.heads // self.kv, dim=1)
        scores = (q @ k.transpose(-2, -1)) * (self.dim ** -0.5)
        if mask is not None:
            scores = scores + mask
        if self.window is not None and k.shape[-2] > self.window:
            key = torch.arange(k.shape[-2], device=x.device)
            query = key[-t:]
            scores = scores.masked_fill(query[:, None] - key >= self.window, float('-inf'))
        y = (scores.softmax(dim=-1) @ v).transpose(1, 2)
        if self.g_proj is not None:
            y = y * self.g_proj(x).sigmoid().unsqueeze(-1)
        return project(self.o_proj, y.reshape(b, t, -1), p)


class ShortConv(nn.Module):
    def __init__(self, c, core):
        super().__init__()
        d = c.hidden_size
        self.width = c.conv_L_cache
        self.kv, self.dim = c.num_key_value_heads, c.head_dim
        self.in_proj = projection(c, 'in_proj', d, 3 * d, core, c.conv_bias)
        self.out_proj = projection(c, 'out_proj', d, d, core, c.conv_bias)
        self.conv = nn.Conv1d(d, d, self.width, groups=d, bias=c.conv_bias)

    def forward(self, x, p, cache, slot):
        b, t, d = x.shape
        gate_in, gate_out, value = project(self.in_proj, x, p).chunk(3, dim=-1)
        u = gate_in * value
        if cache is not None:
            # Store the convolution input in the same per-application cache as KV.
            # Split wide input across K and V; pack extra groups in the head axis.
            groups = (d + 2 * self.kv * self.dim - 1) // (2 * self.kv * self.dim)
            packed = F.pad(u, (0, 2 * groups * self.kv * self.dim - d))
            packed = packed.reshape(b, t, 2 * groups * self.kv, self.dim).transpose(1, 2)
            k, v = packed.chunk(2, dim=1)
            k, v = cache.update(k.contiguous(), v.contiguous(), slot)
            u = torch.cat((k, v), dim=1).transpose(1, 2).reshape(b, k.shape[2], -1)[..., :d]
        u = u[:, -(t + self.width - 1):].transpose(1, 2)
        u = F.pad(u, (max(0, t + self.width - 1 - u.shape[-1]), 0))
        y = self.conv(u).transpose(1, 2)
        return project(self.out_proj, gate_out * y, p)


class Block(nn.Module):
    def __init__(self, c, i, kind):
        super().__init__()
        core = c.loop_core_start <= i < c.loop_core_end
        self.is_conv = kind == 'conv'
        if self.is_conv:
            self.conv = ShortConv(c, core)
        else:
            self.self_attn = Attention(c, core, kind)
        self.feed_forward = FeedForward(c, core)
        self.operator_norm = Norm(c.hidden_size, c.norm_eps)
        self.ffn_norm = Norm(c.hidden_size, c.norm_eps)
        self.post_operator_norm = Norm(c.hidden_size, c.norm_eps) if c.use_sandwich_norm else nn.Identity()
        self.post_ffn_norm = Norm(c.hidden_size, c.norm_eps) if c.use_sandwich_norm else nn.Identity()

    def forward(self, h, p, mask, tables, cache, slot, msg=None, op=None, ffn=None):
        x = self.operator_norm(h)
        if msg is not None:
            x = op(x, msg)
        if self.is_conv:
            y = self.conv(x, p, cache, slot)
        else:
            y = self.self_attn(x, p, mask, tables, cache, slot)
        h = h + self.post_operator_norm(y)
        x = self.ffn_norm(h)
        if msg is not None:
            x = ffn(x, msg)
        return h + self.post_ffn_norm(self.feed_forward(x, p))


class Reader(nn.Module):
    def __init__(self, c):
        super().__init__()
        self.norm = Norm(c.hidden_size, c.norm_eps)
        self.query = nn.Parameter(torch.zeros(c.hidden_size))
        self.scale = c.hidden_size ** -0.5

    def forward(self, checkpoints):
        x = self.norm(checkpoints)
        w = ((x * self.query).sum(-1) * self.scale).softmax(-1)
        return (w.unsqueeze(-1) * x).sum(-2)


class Controller(nn.Module):
    def __init__(self, c):
        super().__init__()
        d, r = c.hidden_size, c.loop_controller_rank
        self.x_norm = Norm(d, c.norm_eps)
        self.m_norm = Norm(d, c.norm_eps)
        self.down_x = nn.Linear(d, r, bias=False)
        self.down_m = nn.Linear(d, r, bias=False)
        self.forget_weight = nn.Linear(r, d, bias=False)
        self.gain_weight = nn.Linear(r, d, bias=False)

    def forward(self, x, msg):
        z = F.silu(self.down_x(self.x_norm(x)) + self.down_m(self.m_norm(msg)))
        return x * (1 - 0.5 * self.forget_weight(z).tanh()) + msg * self.gain_weight(z).tanh()


class TiedHead(nn.Module):
    def __init__(self, weight):
        super().__init__()
        self.weight = weight

    def forward(self, x):
        return F.linear(x, self.weight)


class Model(nn.Module):
    def __init__(self, config):
        super().__init__()
        c = SimpleNamespace(**config)
        self.config = c
        self.start, self.end = c.loop_core_start, c.loop_core_end
        core_len = self.end - self.start
        self.depth = c.num_hidden_layers
        c.num_hidden_layers += core_len * (c.loop_num_passes - 1)
        self.model = nn.Module()
        self.model.lm = nn.Module()
        lm = self.model.lm
        lm.embed_tokens = nn.Embedding(c.vocab_size, c.hidden_size, padding_idx=c.pad_token_id)
        lm.embedding_norm = Norm(c.hidden_size, c.norm_eps)
        lm.layers = nn.ModuleList(Block(c, i, kind) for i, kind in enumerate(c.layer_types))
        self.model.readers = nn.ModuleList(Reader(c) for _ in range(core_len))
        self.model.op_ctrls = nn.ModuleList(Controller(c) for _ in range(core_len))
        self.model.ffn_ctrls = nn.ModuleList(Controller(c) for _ in range(core_len))
        self.lm_head = TiedHead(lm.embed_tokens.weight)

    def port_embed(self, ids):
        return self.model.lm.embed_tokens(ids)

    def port_tables(self, pos):
        tables = []
        for kind in ('full_attention', 'sliding_attention'):
            rope = self.config.rope_parameters[kind]
            dim = int(self.config.head_dim * rope.get('partial_rotary_factor', 1.0))
            inv = rope['rope_theta'] ** (-torch.arange(0, dim, 2, device=pos.device, dtype=torch.float32) / self.config.head_dim)
            phase = pos[:, None, :, None].float() * inv
            phase = F.pad(phase, (0, (self.config.head_dim - dim) // 2))
            phase = torch.cat((phase, phase), dim=-1)
            tables.extend((phase.cos(), phase.sin()))
        return tuple(tables)

    def port_run(self, h, mask, tables, cache):
        blocks = self.model.lm.layers
        slot = 0
        for i in range(self.start):
            h = blocks[i](h, 0, mask, tables, cache, slot)
            slot += 1
        prelude = h
        previous = None
        for p in range(self.config.loop_num_passes):
            h = prelude
            checkpoints = []
            for i in range(self.start, self.end):
                j = i - self.start
                msg = None if previous is None else self.model.readers[j](previous)
                h = blocks[i](h, p, mask, tables, cache, slot, msg,
                              self.model.op_ctrls[j], self.model.ffn_ctrls[j])
                slot += 1
                if i in self.config.loop_checkpoint_layers:
                    checkpoints.append(h)
            previous = torch.stack(checkpoints, dim=2) if checkpoints else None
        for i in range(self.end, self.depth):
            h = blocks[i](h, 0, mask, tables, cache, slot)
            slot += 1
        return h

    def port_norm(self):
        return self.model.lm.embedding_norm

    def port_head(self):
        return self.lm_head

    def forward(self, input_ids, use_cache=False):
        h = self.port_embed(input_ids)
        pos = torch.arange(input_ids.shape[1], device=input_ids.device)
        tables = self.port_tables(pos.unsqueeze(0).expand_as(input_ids))
        mask = h.new_zeros((1, 1, pos.numel(), pos.numel()))
        mask = mask.masked_fill(pos[:, None] < pos, float('-inf'))
        return self.port_head()(self.port_norm()(self.port_run(h, mask, tables, None)))


def build(config: dict) -> nn.Module:
    return Model(config)
