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
    r0 = aten.conv2d.default(_v(ins[0], [1, 160, 8, 8], [10240, 64, 8, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 640, 8, 8], [40960, 64, 8, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.silu_.default(_v(op1, [1, 640, 8, 8], [40960, 64, 8, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 640, 8, 8])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params['n']), int(params['k'])
    tiles = (n + 127) // 128
    rows = torch.zeros((tiles, k + 1, 128), dtype=torch.float64)
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        if getattr(module, 'op0_bias', None) is not None:
            bias = bias + module.op0_bias.double() * scale
    else:
        weight = getattr(module, 'weight', getattr(module, 'op0_weight', None)).double().reshape(n, k)
        bias = getattr(module, 'bias', getattr(module, 'op0_bias', None))
    for tile in range(tiles):
        lo, hi = tile * 128, min(n, (tile + 1) * 128)
        if params['bias'] and bias is not None:
            rows[tile, 0, :hi-lo] = bias.reshape(n)[lo:hi]
        if params['act_out0'] == 'hardsigmoid':
            rows[tile, 0, :hi-lo] += 3
        rows[tile, 1:, :hi-lo] = weight[lo:hi].T
    weights = rows[:, 1:, :]
    _, exponent = torch.frexp(weights.abs().amax(dim=2, keepdim=True))
    step = torch.ldexp(torch.ones_like(weights), exponent - 5)
    coarse = torch.round(weights / step) * step
    combined = rows.new_zeros((tiles, 2*k + 2, 128))
    _, be = torch.frexp(rows[:, 0].abs().amax(dim=1, keepdim=True))
    bs = torch.ldexp(torch.ones_like(rows[:, 0]), be - 4)
    combined[:, 0] = torch.round(rows[:, 0] / bs) * bs
    combined[:, 1] = rows[:, 0] - combined[:, 0]
    combined[:, 2::2] = coarse
    combined[:, 3::2] = weights - coarse
    return {'coeff': torch.cat((combined.reshape(-1, 128), rows.new_full((1, 128), -3.0), rows.new_full((1, 128), 3.0)))}
