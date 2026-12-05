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
    r0 = aten.conv2d.default(_v(ins[0], [1, 24, 28, 28], [18816, 784, 28, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 88, 28, 28], [68992, 784, 28, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 88, 28, 28], [68992, 784, 28, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 88, 28, 28])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Pack split bias and one coefficient row per reduction element."""
    n, k = params['n'], params['k']
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None))
    weight = weight.detach().double().reshape(n, k)
    bias = getattr(module, 'op0_bias', getattr(module, 'bias', None))
    bias = bias.detach().double().reshape(n) if params['bias'] and bias is not None else weight.new_zeros(n)
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale

    rows = torch.zeros(((n + 127) // 128, 3 * k + 2, 128), dtype=torch.float64)
    for tile, block in enumerate(rows):
        lo, hi = tile * 128, min(n, (tile + 1) * 128)
        b = bias[lo:hi]
        bexp = torch.frexp(b.abs().amax())[1]
        bstep = torch.ldexp(torch.ones_like(bexp, dtype=b.dtype), bexp - 4)
        bcoarse = (b / bstep).round() * bstep
        block[0, :hi - lo] = bcoarse
        block[1, :hi - lo] = b - bcoarse
        w = weight[lo:hi].T
        exponent = torch.frexp(w.abs().amax(dim=1, keepdim=True))[1]
        step = torch.ldexp(torch.ones_like(w[:, :1]), exponent - 4)
        coarse = (w / step).round() * step
        residual = w - coarse
        rexp = torch.frexp(residual.abs().amax(dim=1, keepdim=True))[1]
        rstep = torch.ldexp(torch.ones_like(w[:, :1]), rexp - 4)
        mid = (residual / rstep).round() * rstep
        block[2::3, :hi - lo] = coarse
        block[3::3, :hi - lo] = mid
        block[4::3, :hi - lo] = residual - mid
    return {'coeff': torch.cat((rows.reshape(-1, 128), rows.new_zeros((1, 128)))).numpy()}
