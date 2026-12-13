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
    r0 = aten.batch_norm.default(_v(ins[0], [1, 32, 240, 320], [2457600, 76800, 320, 1], 0), module.weight, module.bias, module.running_mean, module.running_var, False, 0.1, 0.001, True)
    op0 = _pick(r0, 0)  # step 1
    return {"out0": _out(op0, [1, 32, 240, 320])}
# ---- end of the frozen reference ----


def fold(module, **params):
    scale = module.weight.float() * torch.rsqrt(module.running_var.float() + 0.001)
    bias = module.bias.float() - module.running_mean.float() * scale
    def pack(value):
        width = params['in0_d3']
        value = torch.nn.functional.pad(value.flatten(), (0, (-value.numel()) % 4))
        value = value.reshape(-1, 4).repeat_interleave(width, dim=1)
        value = torch.nn.functional.pad(value, (0, (-4 * width) % 128))
        return value.reshape(-1, 128)

    # Keep the leading power of two exact and encode the remainder separately.
    high = torch.sign(scale) * torch.exp2(torch.floor(torch.log2(scale.abs())))
    rem = scale - high
    mid = torch.nan_to_num(torch.sign(rem) * torch.exp2(torch.floor(torch.log2(rem.abs()))))
    bias_high = torch.sign(bias) * torch.exp2(torch.floor(torch.log2(bias.abs())))
    bias_high = torch.nan_to_num(bias_high)
    bias_rem = bias - bias_high
    bias_mid = torch.nan_to_num(torch.sign(bias_rem) * torch.exp2(torch.floor(torch.log2(bias_rem.abs()))))
    return {'c0': pack(high), 'c1': pack(bias_rem - bias_mid), 'c2': pack(mid), 'c3': pack(bias_high), 'c4': pack(rem - mid), 'c5': pack(bias_mid)}
