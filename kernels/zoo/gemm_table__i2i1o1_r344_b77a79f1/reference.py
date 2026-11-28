# ---- frozen reference (stage 1): do not change ----
"""The call's reference: the model's own operation, written by the harness (spec §4.9 Two stages).
Each operation is the model's own ATen call with its recorded arguments; an input is read through its
recorded view with torch.as_strided."""
import torch

def _v(t, shape, stride, offset):
    """A tensor read through its recorded view (shape, stride, offset on its storage)."""
    if not stride:
        return t.reshape(shape)
    return torch.as_strided(t, tuple(shape), tuple(stride), int(offset))


def _l(res, k, shape, stride, offset):
    """A record's own earlier result k, read as the model read it."""
    t = _pick(res, k)
    if list(t.shape) == list(shape) and (not stride or (list(t.stride()) == list(stride)
                                                         and t.storage_offset() == int(offset))):
        return t
    return _v(t, shape, stride, offset)


def _p(t, shape):
    """A parameter read at the shape its record read it (a view of it: reshaped, or expanded)."""
    if list(t.shape) == list(shape):
        return t
    n = 1
    for d in shape:
        n *= int(d)
    return t.reshape(tuple(shape)) if t.numel() == n else t.expand(tuple(shape))


def _pick(res, k):
    """Result k of a record (one tensor, or a tuple of them)."""
    return res[k] if isinstance(res, (tuple, list)) else res


def _out(t, shape):
    """An output in its stored shape."""
    return t.contiguous().reshape(tuple(shape))


def _sub(module, prefix):
    """The natural parameters of one operation of the call, by their own names."""
    import types
    return types.SimpleNamespace(**{k[len(prefix):]: v for k, v in vars(module).items() if k.startswith(prefix)})


def reference(module, *ins, _round=None, **params):
    aten = torch.ops.aten
    r_ = _round or (lambda t, where: t)
    import types
    ins = tuple(t.clone() for t in ins)  # an in-place operation below writes on its own copies
    module = types.SimpleNamespace(**{k: v.clone() if hasattr(v, 'clone') else v
                                      for k, v in vars(module).items()})
    r0 = aten.conv2d.default(_v(ins[0], [1, 192, 16, 16], [49152, 256, 16, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 128, 16, 16], [32768, 256, 16, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.silu_.default(_v(op1, [1, 128, 16, 16], [32768, 256, 16, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([_v(ins[1], [1, 128, 16, 16], [32768, 256, 16, 1], 0), _v(op2, [1, 128, 16, 16], [32768, 256, 16, 1], 0)], 1)
    op3 = _pick(r0, 0)  # step 0
    return {"out0": _out(op3, [1, 256, 16, 16])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = params['n'], params['k']
    scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
    weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
    bias = module.op1_bias - module.op1_running_mean * scale if params['bias'] else scale.new_zeros(n)
    rows = torch.cat((bias[:, None], weight), dim=1).T
    shift = n % 128
    rows = torch.nn.functional.pad(rows, (shift, (-n - shift) % 128))
    rows = rows.reshape(k + 1, -1, 128).transpose(0, 1)
    _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.ldexp(torch.ones_like(rows[..., :1]), exponent - 4)
    coarse = torch.round(rows / step) * step
    if params['in0_d2'] == 192 and params['m'] % 192 in (64, 128) and params['m'] % 128 == 0 and k % 24 == 0 and shift == 0:
        # Match gather_phase: group by tap modulo three within each block.
        # The split pattern repeats every 24 taps, even in 48-tap blocks.
        parts = [torch.stack((coarse[:, 0], rows[:, 0] - coarse[:, 0]), dim=1)]
        block_size = 48 if k % 48 == 0 else 24
        for block in range(0, k, block_size):
            for tap in range(3):
                for offset in range(tap, block_size, 3):
                    i = block + offset + 1
                    parts.append(torch.stack((coarse[:, i], rows[:, i] - coarse[:, i]), dim=1) if (tap == 2 and offset % 24 != 2) or offset % 24 == 10 else rows[:, i:i + 1])
        packed = torch.cat(parts, dim=1).reshape(-1, 128)
        return {'coeff': packed}
    if params['in0_d2'] == 240 and params['m'] == 64 and k % 15 == 0:
        parts = [torch.stack((coarse[:, 0], rows[:, 0] - coarse[:, 0]), dim=1)]
        taps = (i for phase in range(15) for i in range(phase, k, 15)) if k <= 240 else range(k)
        for i in taps:
            parts.append(torch.stack((coarse[:, i + 1], rows[:, i + 1] - coarse[:, i + 1]), dim=1) if i % 3 == 2 or i % 15 == 10 else rows[:, i + 1:i + 2])
        return {'coeff': torch.cat(parts, dim=1).reshape(-1, 128)}
    return {'coeff': torch.stack((coarse, rows - coarse), dim=2).reshape(-1, 128)}
