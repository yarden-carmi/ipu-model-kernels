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
    channels = int(params["channels"])
    batched = params["in0_d0"] > 1
    def split(values, mantissa=5):
        values = values.reshape(-1, 1).expand(-1, 128)
        peak = values.abs().amax(1, keepdim=True).clamp_min(1e-30)
        step = 2.0 ** (torch.floor(torch.log2(peak)) - mantissa)
        coarse = torch.round(values / step) * step
        return torch.stack((coarse, values - coarse), dim=1).flatten(0, 1)
    return {
        "gamma": split(module.weight * channels**0.5, mantissa=6),
        "beta": split(module.bias, mantissa=6) if not batched else torch.zeros(1, 128),
        "crow": split(torch.tensor([1 / channels]), mantissa=6) if not batched else torch.zeros(1, 128),
        "beta_packed": split(module.bias) if batched else torch.zeros(1, 128),
        "crow_packed": split(torch.tensor([1 / channels])) if batched else torch.zeros(1, 128),
        "epsilon": torch.tensor([params["eps"] * channels, 1.0, 0.5]).reshape(-1, 1).expand(-1, 128).contiguous(),
    }
