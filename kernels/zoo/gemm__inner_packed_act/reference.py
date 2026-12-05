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
    n, k = params['n'], params['k']
    if hasattr(module, 'op1_weight'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = getattr(module, 'bias', None)
    rows = torch.zeros(((n + 127) // 128, 2 * k + 2, 128), dtype=torch.float64)
    for tile, block in enumerate(rows):
        lo, hi = tile * 128, min(n, (tile + 1) * 128)
        if params['bias'] and bias is not None:
            b = bias.reshape(n)[lo:hi]
            exponent = torch.frexp(b.abs().amax())[1]
            step = torch.ldexp(torch.ones_like(exponent, dtype=b.dtype), exponent - 4)
            coarse = torch.round(b / step) * step
            block[0, :hi - lo] = coarse
            block[1, :hi - lo] = b - coarse
        w = weight[lo:hi].T
        exponent = torch.frexp(w.abs().amax(dim=1, keepdim=True))[1]
        local = torch.frexp(w.abs())[1]
        step = torch.ldexp(torch.ones_like(w), torch.maximum(local - 4, exponent - 7))
        coarse = torch.round(w / step) * step
        residual = w - coarse
        exponent2 = torch.frexp(residual.abs().amax(dim=1, keepdim=True))[1]
        step2 = torch.ldexp(torch.ones_like(exponent2, dtype=w.dtype), exponent2 - 4)
        mid = torch.round(residual / step2) * step2
        block[2::2, :hi - lo] = coarse
        block[3::2, :hi - lo] = residual
    width, height = params['in0_d3'], params['in0_d2']
    if 64 < n <= 96 and 4 <= k <= 32 and k % 4 == 0 and 1 < width <= 32 and height % (128 // width) == 0:
        packed = rows.new_zeros((k, 96))
        packed[:, :n] = weight.T
        packed = packed.reshape(-1, 128)
        exponent = torch.frexp(packed.abs().amax(dim=1, keepdim=True))[1]
        local = torch.frexp(packed.abs())[1]
        step = torch.ldexp(torch.ones_like(packed), torch.maximum(local - 4, exponent - 7))
        coarse = torch.round(packed / step) * step
        residual = packed - coarse
        # Interleave pages in their load order: residual 0, coarse 0,
        # coarse 1, residual 1, coarse 2, residual 2.
        c, r = coarse.reshape(-1, 3, 128), residual.reshape(-1, 3, 128)
        rows[0, 2:2 + 6 * len(c)] = torch.stack(
            (r[:, 0], c[:, 0], c[:, 1], r[:, 1], c[:, 2], r[:, 2]), dim=1
        ).reshape(-1, 128)
    return {'coeff': torch.cat((rows.reshape(-1, 128), rows.new_zeros((1, 128)))).numpy()}
