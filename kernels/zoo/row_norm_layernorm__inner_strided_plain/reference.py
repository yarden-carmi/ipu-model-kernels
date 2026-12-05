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
    r0 = aten.layer_norm.default(_v(ins[0], [4, 256, 144], [1, 4, 1024], 0), [144], module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [4, 256, 144])}
# ---- end of the frozen reference ----


def fold(module, **params):
    channels = params["channels"]
    def split(tensor, mantissa=5):
        residual = tensor.reshape(-1, 128)
        peak = residual.abs().amax(dim=1, keepdim=True).clamp_min(1e-30)
        step = 2.0 ** (torch.floor(torch.log2(peak)) - mantissa)
        part = torch.round(residual / step) * step
        return torch.cat((part, residual - part))
    def affine(tensor, scale=1, mantissa=5):
        return split(torch.nn.functional.pad(tensor.flatten() * scale, (0, 256 - channels)), mantissa)
    bias = affine(module.bias, mantissa=3)
    bias = torch.cat((bias[:2], split(bias[2:], 3)))
    gain = affine(module.weight, channels**0.5, 5)
    gain = torch.cat((gain[:2], split(gain[2:], 5)))
    return {"gamma": torch.cat((gain,
                               split(torch.full((1, 128), params["eps"] * channels)))),
            "beta": bias, "scalars": torch.cat((split(torch.full((128,), 1 / channels)),
                                                               torch.ones((1, 128)), torch.full((1, 128), 0.5)))}
