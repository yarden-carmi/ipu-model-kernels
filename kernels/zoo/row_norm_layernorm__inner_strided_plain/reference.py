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
    r0 = aten.layer_norm.default(_v(ins[0], [1, 1500, 512], [768000, 1, 1500], 0), [512], module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 1500, 512])}
# ---- end of the frozen reference ----


def fold(module, **params):
    channels = params["channels"]
    if False:
        def split_small(t, mantissa=5):
            residual = t.reshape(-1, 128)
            peak = residual.abs().amax(1, keepdim=True).clamp_min(1e-30)
            step = 2.0 ** (torch.floor(torch.log2(peak)) - mantissa)
            part = torch.round(residual / step) * step
            return torch.cat((part, residual - part))
        def affine_small(t, scale=1, mantissa=5):
            p = torch.nn.functional.pad(t.flatten() * scale, (0, 256 - channels))
            return split_small(p, mantissa)
        return {"gamma": affine_small(module.weight, channels**0.5, 6),
                "beta": affine_small(module.bias),
                "scalars": torch.cat((split_small(torch.full((128,), 1 / channels)), torch.full((1, 128), params["eps"] * channels), torch.zeros((2, 128))))}
    def split(tensor, rounds=2):
        residual = tensor.reshape(-1, 128)
        parts = []
        for _ in range(rounds):
            peak = residual.abs().amax(dim=1, keepdim=True).clamp_min(1e-30)
            step = 2.0 ** (torch.floor(torch.log2(peak)) - 4)
            part = torch.round(residual / step) * step
            parts.append(part)
            residual = residual - part
        return torch.cat([*parts, residual])
    def affine(tensor):
        padded = torch.nn.functional.pad(tensor.reshape(-1), (0, (-channels) % 128))
        if params.get("in0_d0") != 1:
            return split(padded, 1)
        # Match the two affine planes consumed by the single-batch path.
        rows = padded.reshape(-1, 128)
        peak = rows.abs().amax(dim=1, keepdim=True).clamp_min(1e-30)
        step = 2.0 ** (torch.floor(torch.log2(peak)) - 5)
        leading = torch.round(rows / step) * step
        return torch.cat((leading, rows - leading))
    return {"gamma": split(torch.nn.functional.pad(module.weight.reshape(-1), (0, (-channels) % 128))),
            "beta": split(torch.nn.functional.pad(module.bias.reshape(-1), (0, (-channels) % 128))),
            "scalars": torch.cat((split(torch.full((128,), 1 / channels)), torch.full((1, 128), params["eps"]), torch.ones((1, 128))))}
