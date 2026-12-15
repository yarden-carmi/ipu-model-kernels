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
    r0 = aten.stack.default([_v(ins[0], [1, 512, 1024], [524288, 1024, 1], 0), _v(ins[0], [1, 512, 1024], [524288, 1024, 1], 0)], -2)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.layer_norm.default(_v(op0, [1, 512, 2, 1024], [1048576, 2048, 1024, 1], 0), [1024], module.weight, module.bias, 1e-06)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 512, 2, 1024]), "out1": _out(op1, [1, 512, 2, 1024])}
# ---- end of the frozen reference ----


def _fold_old(module, **params):
    """Split the affine parameters and reciprocal channel count into NX8 pieces.

    Constants follow the logical channel order. Only the last constant
    chunk is padded; the output is packed after normalization and affine.
    """
    channels = params["channels"]
    def split(values, bits=4):
        values = values.reshape(-1, 128)
        magnitude = values.abs()
        peak = magnitude.amax(dim=1, keepdim=True).clamp_min(1e-30)
        scale = torch.floor(torch.log2(peak))
        exponent = torch.maximum(torch.floor(torch.log2(magnitude)), scale - 2)
        step = torch.exp2(exponent - bits)
        limit = (2 - 2 ** -bits) * torch.exp2(scale)
        hi = (torch.round(values / step) * step).clamp(-limit, limit)
        return torch.cat((hi, values - hi))
    def affine(values):
        values = torch.nn.functional.pad(values.reshape(-1), (0, (-channels) % 128))
        parts = split(values)
        k = (channels + 127) // 128
        return torch.cat((parts[:k], split(parts[k:])))
    crow = split(torch.full((128,), 1 / channels))
    middle = split(crow[1:])
    return {"gamma": affine(module.weight), "beta": affine(module.bias),
            "epsilon": torch.cat((torch.tensor([params["eps"], 1.0, 1.5])[:, None].expand(-1, 128),
                                   crow[:1], middle[:1], split(middle[1:])))}

def fold(module, **params):
    channels = int(params["channels"])
    padding = (-channels) % 128
    def split(values, pieces=3, mantissa=4):
        residual = values.reshape(-1, 128).float()
        parts = []
        for _ in range(pieces - 1):
            magnitude = residual.abs()
            peak = magnitude.amax(1, keepdim=True).clamp_min(1e-30)
            scale = torch.floor(torch.log2(peak))
            exponent = torch.maximum(torch.floor(torch.log2(magnitude.clamp_min(1e-30))), scale - 2)
            step = torch.exp2(exponent - mantissa)
            part = torch.round(residual / step) * step
            parts.append(part)
            residual = residual - part
        return torch.cat([*parts, residual])
    def affine(values):
        return split(torch.nn.functional.pad(values.reshape(-1).float(), (0, padding)), pieces=3)
    return {"affine": torch.cat((affine(module.weight), affine(module.bias))),
            "const": torch.cat((split(torch.full((128,), 1.0 / channels)),
                                torch.stack((torch.full((128,), float(params["eps"]) * 2.0 ** -48),
                                             torch.full((128,), 2.0 ** -24),
                                             torch.full((128,), 0.5)))))}
