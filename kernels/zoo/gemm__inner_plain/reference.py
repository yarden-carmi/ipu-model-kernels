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
    r0 = aten.linear.default(_v(ins[0], [1, 256, 2048], [524288, 2048, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    op0 = r_(op0, "s0")  # stored
    r0 = aten.add.Tensor(_v(ins[1], [1, 256, 512], [131072, 512, 1], 0), _v(op0, [1, 256, 512], [131072, 512, 1], 0))
    op1 = _pick(r0, 0)  # step 1
    op1 = r_(op1, "s1")  # stored
    r0 = aten.to.dtype(_v(op1, [1, 256, 512], [131072, 512, 1], 0), torch.float32)
    r1 = aten.pow.Tensor_Scalar(_l(r0, 0, [1, 256, 512], [131072, 512, 1], 0), 2)
    r2 = aten.mean.dim(_fl(_l(r1, 0, [1, 256, 512], [131072, 512, 1], 0)), [-1], True)
    r3 = aten.add.Tensor(_l(r2, 0, [1, 256, 1], [256, 1, 1], 0), 1e-06)
    r4 = aten.rsqrt.default(_l(r3, 0, [1, 256, 1], [256, 1, 1], 0))
    r5 = aten.mul.Tensor(_l(r0, 0, [1, 256, 512], [131072, 512, 1], 0), _l(r4, 0, [1, 256, 1], [256, 1, 1], 0))
    r6 = aten.mul.Tensor(module.op2_weight, _l(r5, 0, [1, 256, 512], [131072, 512, 1], 0))
    op2 = _pick(r6, 0)  # step 2
    return {"out0": _out(op2, [1, 256, 512])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = module.op0_weight.shape
    w = module.op0_weight.reshape(n // 128, 128, k).transpose(1, 2)
    # Pick the lower binade when clipping a handful of outliers costs less
    # than doubling the grid step across all 128 weights.
    step = torch.exp2(torch.floor(torch.log2(w.abs().amax(dim=-1, keepdim=True).clamp_min(1e-30))) - 6)
    upper = (w / step).round().clamp(-127, 127) * step
    lower = (w / (step / 2)).round().clamp(-127, 127) * (step / 2)
    w = torch.where((w - lower).square().sum(-1, keepdim=True) <
                    (w - upper).square().sum(-1, keepdim=True), lower, upper)
    eps = params['s2_eps']
    # Use a power of four so an epsilon-only row has an exact inverse RMS.
    import math
    target = 4.0 ** round(math.log(eps, 4)) if eps else 0.0
    correction = target / eps if eps else 1.0
    gamma = (module.op2_weight * math.sqrt(correction)).reshape(-1, 128)
    peak = gamma.abs().amax(dim=1, keepdim=True).clamp_min(1e-30)
    step = torch.exp2(torch.floor(torch.log2(peak)) - 6)
    hi = torch.round(gamma / step).clamp(-127, 127) * step
    return {
        'w': w.contiguous().reshape(-1, 128),
        'gamma': torch.stack((hi, gamma - hi), dim=1).reshape(-1, 128),
        'norm_constants': torch.tensor([correction / n, target])[:, None].expand(-1, 128).contiguous(),
    }
