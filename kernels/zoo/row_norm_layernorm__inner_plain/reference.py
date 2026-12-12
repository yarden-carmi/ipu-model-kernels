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
    r0 = aten.layer_norm.default(_v(ins[0], [1, 1814, 384], [696576, 384, 1], 0), [384], module.weight, module.bias, 1e-06)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 1814, 384])}
# ---- end of the frozen reference ----


def fold(module, **params):
    channels = int(params["channels"])
    def split(t):
        residual = t.reshape(-1, 128)
        peak = residual.abs().amax(1, keepdim=True).clamp_min(1e-30)
        step = 2.0 ** (torch.floor(torch.log2(peak)) - 5)
        part = torch.round(residual / step) * step
        return torch.cat((part, residual - part))
    def affine(t):
        return split(torch.nn.functional.pad(t.reshape(-1).float(), (0, (-channels) % 128)))
    return {"gamma": affine(module.weight), "beta": affine(module.bias),
            "crow": torch.cat((split(torch.full((128,), 1 / channels)), torch.full((1, 128), params["eps"])))}
    c = params["channels"]
    def split(x, pieces=2):
        x = x.reshape(-1, 128)
        parts = []
        for _ in range(pieces - 1):
            peak = x.abs().amax(dim=1, keepdim=True).clamp_min(1e-30)
            step = torch.exp2(torch.floor(torch.log2(peak)) - 6)
            hi = torch.round(x / step) * step
            parts.append(hi)
            x = x - hi
        return torch.stack((*parts, x), dim=1).reshape(-1, 128)
    def padded(x):
        return torch.nn.functional.pad(x.reshape(-1), (0, (-c) % 128))
    scalars = torch.tensor([1 / c, params["eps"] * c], dtype=torch.float32)[:, None].repeat(1, 128)
    return {"gamma": split(padded(module.weight) * (0.5 * c**0.5), 3),
            "beta": split(padded(module.bias), 3),
            "scalars": torch.cat((split(scalars), torch.tensor([[3.0], [0.5]]).repeat(1, 128)))}
    channels = int(params["channels"])
    padding = (-channels) % 128

    def split(t, pieces=2, mantissa=5):
        residual = t.reshape(-1, 128)
        parts = []
        for _ in range(pieces - 1):
            peak = residual.abs().amax(1, keepdim=True).clamp_min(1e-30)
            step = 2.0 ** (torch.floor(torch.log2(peak)) - mantissa)
            part = torch.round(residual / step) * step
            parts.append(part)
            residual = residual - part
        return torch.cat([*parts, residual])

    def affine(t):
        return split(torch.nn.functional.pad(t.reshape(-1).float(), (0, padding)))

    return {"gamma": affine(module.weight), "beta": affine(module.bias),
            "crow": split(torch.full((128,), 1 / channels)),
            "epsilon": torch.full((128,), params["eps"])}
    """Split the affine parameters and reciprocal into NX8 residual pieces.

    Constants follow the logical view's channel order, which is also the
    order of the direct output stores. Only the last chunk is padded.
    """
    channels = params["channels"]
    def split(values, bits=6):
        values = values.reshape(-1, 128)
        magnitude = values.abs()
        peak = magnitude.amax(dim=1, keepdim=True).clamp_min(1e-30)
        scale = torch.floor(torch.log2(peak))
        exponent = torch.maximum(torch.floor(torch.log2(magnitude)), scale)
        step = torch.exp2(exponent - bits)
        limit = (2 - 2 ** -bits) * torch.exp2(scale)
        hi = (torch.round(values / step) * step).clamp(-limit, limit)
        return torch.cat((hi, values - hi))
    def affine(values):
        values = torch.nn.functional.pad(values.reshape(-1), (0, (-channels) % 128))
        parts = split(values)
        k = (channels + 127) // 128
        return torch.cat((parts[:k], split(parts[k:])))
    crow = split(torch.full((128,), 1 / channels), 5)
    middle = split(crow[1:], 5)
    return {"gamma": affine(module.weight), "beta": affine(module.bias),
            "epsilon": torch.cat((torch.tensor([params["eps"], 1.0, 1.5])[:, None].expand(-1, 128),
                                   crow[:1], middle[:1], split(middle[1:], 5)))}
