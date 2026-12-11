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
    r0 = aten.view.default(_v(ins[0], [1, 128, 768], [98304, 768, 1], 0), [-1, 768])
    r1 = aten.addmm.default(module.bias, _l(r0, 0, [128, 768], [768, 1], 0), module.weight)
    r2 = aten.view.default(_l(r1, 0, [128, 2304], [2304, 1], 0), [1, 128, 2304])
    op0 = _pick(r2, 0)  # step 0
    return {"out0": _out(op0, [1, 128, 2304])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Pack each output channel's bias and K-lane weight rows."""
    k, n = int(params["k"]), int(params["n"])
    scale = module.op1_lambda1.double().reshape(n) if hasattr(module, 'op1_lambda1') else torch.ones(n, dtype=torch.double)
    raw = module.op0_weight if hasattr(module, 'op0_weight') else module.weight
    if raw.shape == (k, n) and k != n and not hasattr(module, 'op0_weight'):
        raw = raw.T
    weight = raw.double().reshape(n, k) * scale[:, None]
    braw = module.op0_bias if hasattr(module, 'op0_bias') else getattr(module, 'bias', None)
    bias = braw.double().reshape(n) * scale if params["bias"] else weight.new_zeros(n)
    weight = torch.nn.functional.pad(weight, (0, (-k) % 128)).reshape(n, -1, 128)
    b = weight.new_zeros((n, 1, 128))
    b[:, 0, 0] = bias
    data = torch.cat((b, weight), dim=1).reshape(-1, 128)
    def split(x):
        _, e = torch.frexp(x.abs().amax(dim=1, keepdim=True))
        step = torch.ldexp(torch.ones_like(x), e - 6)
        hi = (x / step).round() * step
        rem = x - hi
        _, e2 = torch.frexp(rem.abs().amax(dim=1, keepdim=True))
        step2 = torch.ldexp(torch.ones_like(rem), e2 - 6)
        mid = (rem / step2).round() * step2
        return torch.stack((hi, mid, rem - mid), dim=1).reshape(-1, 128)
    return {"w": split(data)}
