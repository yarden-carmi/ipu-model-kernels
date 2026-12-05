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
    r0 = aten.batch_norm.default(_v(ins[0], [2, 32, 512], [16384, 1, 32], 0), module.weight, module.bias, module.running_mean, module.running_var, False, 0.1, 1e-05, True)
    op0 = _pick(r0, 0)  # step 1
    return {"out0": _out(op0, [2, 32, 512])}
# ---- end of the frozen reference ----


def fold(module, **params):
    scale = module.weight.float() * torch.rsqrt(module.running_var.float() + 1e-5)
    bias = module.bias.float() - module.running_mean.float() * scale
    def pack(value):
        return value.reshape(-1, 1).expand(-1, 128).contiguous()

    # Each gain component shares the input format. The rounded leading
    # component is exact in e1 and e2; the residual gets its own row scale.
    scale = scale[:params['in0_d2']]
    bias = bias[:params['in0_d2']]
    def step(value):
        return torch.exp2(torch.floor(torch.log2(value.abs().clamp_min(2.0**-100))) - 5)

    unit = step(scale)
    high = (scale / unit).round() * unit

    # A product of two representable factors has a finer grid than one
    # coefficient. Choose the factor that minimizes the e2 product error.
    factors = torch.arange(32, 64, dtype=bias.dtype, device=bias.device) / 32
    quotient = bias[:, None] / factors
    unit = step(quotient)
    encoded = (quotient / unit).round().clamp(-63, 63) * unit
    choice = (encoded * factors - bias[:, None]).abs().argmin(dim=1)
    factor = factors[choice]
    return {'c0': pack(high), 'c1': pack(bias / factor), 'c2': pack(scale - high),
            'c3': pack(torch.cat((factor, factor[:1])))}
