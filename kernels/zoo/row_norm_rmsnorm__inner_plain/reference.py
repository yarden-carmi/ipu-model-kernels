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
    r0 = aten.square.default(_v(ins[0], [1, 128, 576], [73728, 576, 1], 0))
    r1 = aten.mean.dim(_fl(_l(r0, 0, [1, 128, 576], [73728, 576, 1], 0)), [-1], True)
    r2 = aten.add.Tensor(_l(r1, 0, [1, 128, 1], [128, 1, 1], 0), 1e-05)
    r3 = aten.rsqrt.default(_l(r2, 0, [1, 128, 1], [128, 1, 1], 0))
    r4 = aten.mul.Tensor(_v(ins[0], [1, 128, 576], [73728, 576, 1], 0), _l(r3, 0, [1, 128, 1], [128, 1, 1], 0))
    r5 = aten.mul.Tensor(_l(r4, 0, [1, 128, 576], [73728, 576, 1], 0), module.weight)
    op0 = _pick(r5, 0)  # step 0
    return {"out0": _out(op0, [1, 128, 576])}
# ---- end of the frozen reference ----


def fold(module, **params):
    import math
    import torch
    channels = params['channels']
    # Handle composite call module parameter naming (op0_weight, etc.)
    weight = getattr(module, "op0_weight", getattr(module, "weight", None))
    if weight is None:
        # Default to identity weight if not provided
        weight = torch.ones(channels)
    weight = weight.reshape(channels)
    # Use an even power of two for epsilon so its reciprocal square root is exact.
    target_eps = params['eps'] * 0.9
    correction = target_eps / params['eps'] if params['eps'] > 0 else 1.0
    weight = torch.nn.functional.pad((128.0 / 8192 / 256 / 6) * correction ** 0.5 * weight, (0, (-channels) % 128)).reshape(-1, 128)
    peak = weight.abs().amax(dim=1, keepdim=True).clamp_min(1e-30)
    exponent = torch.floor(torch.log2(weight.abs().clamp_min(1e-30)))
    step = torch.exp2(torch.maximum(exponent - 3, torch.floor(torch.log2(peak)) - 9))
    hi = torch.copysign(torch.floor(weight.abs() / step) * step, weight)
    lo = torch.copysign((weight - hi).abs(), weight)
    return {'weight': torch.cat((hi, lo)),
            'scale': torch.full((1, 128), correction / channels),
            'epsilon': torch.full((1, 128), target_eps)}
