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
    r0 = aten.conv2d.default(_v(ins[0], [1, 40, 14, 14], [7840, 196, 14, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 240, 14, 14], [47040, 196, 14, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.hardswish_.default(_v(op1, [1, 240, 14, 14], [47040, 196, 14, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 240, 14, 14])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params['n']), int(params['k'])
    if hasattr(module, 'op1_weight'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = module.bias.double() if params['bias'] else None
    chunks = (k + 127) // 128
    rows = torch.zeros((n, 3 * chunks + 3, 128), dtype=torch.float64)
    for channel in range(n):
        for chunk in range(chunks):
            values = weight[channel, chunk * 128:(chunk + 1) * 128]
            for part in range(3):
                _, exponent = torch.frexp(values.abs().max())
                step = torch.ldexp(torch.ones_like(exponent), exponent - 5)
                coarse = torch.round(values / step) * step
                rows[channel, 3 + 3 * chunk + part, :len(values)] = coarse
                values = values - coarse
        if bias is not None:
            value = bias[channel]
            for part in range(3):
                _, exponent = torch.frexp(value.abs())
                step = torch.ldexp(torch.ones_like(exponent), exponent - 4)
                coarse = torch.round(value / step) * step
                rows[channel, part, :] = coarse
                value = value - coarse
    guard = torch.tensor([
        -3.96875, 3., -3 / 256, 1 / 128, 1 / 4,
        -1/64, 1/16384, 1/512, 1/32768, -2**-16, 2**-16,
        0.5, -15.75, -31/512, 1/256, 1/32, -2**-126, 2**-12, 2**-28, 2**-90,
        -7/512, 1/256, 1/8
    ])[:, None].expand(-1, 128)
    # LD.MASK consumes bytes, not decoded elements. At E1 scale 0,
    # encode each requested byte with the corresponding exact value.
    masks = torch.full((10, 128), 1., dtype=torch.float64)
    width = params['in0_d3']
    for y in range(9):
        bits = 0
        if width <= 14:
            bits = ((1 << width) - 1) << (y * width)
        for byte in range(16):
            code = (bits >> (8 * byte)) & 255
            mantissa = (code & 63) / 64
            masks[y, byte] = (-1 if code & 128 else 1) * (mantissa + (0 if code & 64 else 1))
    masks[:, 16:32] = -63/64  # all lanes, for reshaping and the packed path
    return {'coeff': rows.reshape(-1, 128), 'guard': guard, 'masks': masks}
