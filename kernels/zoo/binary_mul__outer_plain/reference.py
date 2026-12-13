# ---- frozen reference (stage 1): do not change ----
"""The call's reference: the model's own operation, written by the harness (spec §4.9 Two stages).
Each operation is the model's own ATen call with its recorded arguments; an input is read through its
recorded view with torch.as_strided."""
import torch

def _v(t, shape, stride, offset):
    """A tensor read through its recorded view (shape, stride, offset on its storage)."""
    if not stride:
        return t.reshape(shape)
    n = 1
    for d in shape:
        n *= int(d)
    top = int(offset) + sum((int(d) - 1) * int(s) for d, s in zip(shape, stride)) if n else -1
    if top >= t.numel() and n == t.numel():
        # the view reaches past the stored tensor, which holds exactly the elements it reads (a slice of a larger
        # storage the capture copied alone: a decode step's row of the key/value cache): in the view's own order
        return t.reshape(tuple(shape))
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


def _fl(t):
    """A tensor a floating-point operation reads, as FP32 when it is boolean or integer."""
    return t if t.is_floating_point() else t.float()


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
        return value.repeat(params['in0_d0']).reshape(-1, 1).expand(-1, 128).contiguous()

    # Round the leading digit on the coefficient's own NX8 grid.
    scale_step = torch.exp2(torch.floor(torch.log2(scale.abs().clamp_min(torch.finfo(scale.dtype).tiny))) - 4)
    high = torch.round(scale / scale_step) * scale_step
    step = torch.exp2(torch.floor(torch.log2(bias.abs().clamp_min(torch.finfo(bias.dtype).tiny))) - 6)
    bias_hi = torch.round(bias / step) * step
    return {'c0': pack(high), 'c1': pack(bias_hi), 'c2': pack(scale - high), 'c3': pack(bias - bias_hi)}
