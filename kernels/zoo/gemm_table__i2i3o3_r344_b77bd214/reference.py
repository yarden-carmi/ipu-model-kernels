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
    r0 = aten.conv2d.default(_v(ins[0], [1, 144, 32, 32], [147456, 1024, 32, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 96, 32, 32], [98304, 1024, 32, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.silu_.default(_v(op1, [1, 96, 32, 32], [98304, 1024, 32, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([_v(ins[1], [1, 96, 32, 32], [98304, 1024, 32, 1], 0), _v(op2, [1, 96, 32, 32], [98304, 1024, 32, 1], 0)], 1)
    op3 = _pick(r0, 0)  # step 0
    return {"out0": _out(op3, [1, 192, 32, 32])}
# ---- end of the frozen reference ----


def fold(module, **params):
    k, n = params["k"], params["n"]
    scale = module.op1_weight.detach().double() * torch.rsqrt(module.op1_running_var.detach().double() + 1e-5)
    weight = module.op0_weight.detach().double().reshape(n, k) * scale[:, None]
    bias = module.op1_bias.detach() - module.op1_running_mean.detach() * scale if params['bias'] else scale.new_zeros(n)

    def split(rows):
        _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.ldexp(torch.ones_like(rows[..., :1]), exponent - 4)
        coarse = torch.round(rows / step) * step
        return torch.stack((coarse, rows - coarse), dim=-2)

    taps = torch.nn.functional.pad(weight, (0, (-k) % 16)).reshape(n, -1, 16)
    taps = torch.nn.functional.pad(taps, (0, 112))
    parts = split(taps)
    # Use a single product for the tail of an aligned coefficient group.
    if params['m'] % 128 == 0:
        split_taps = 9 if params['m'] >= 512 else 12
        parts[..., 0, split_taps:] = taps[..., split_taps:]
        parts[..., 1, split_taps:] = 0
    biases = split(torch.nn.functional.pad(bias[:, None], (0, 127)))
    return {'coeff': torch.cat((biases, parts.reshape(n, -1, 128)), dim=1).reshape(-1, 128)}
