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
    r0 = aten.view.default(_v(ins[0], [1, 64, 3072], [196608, 3072, 1], 0), [-1, 3072])
    r1 = aten.addmm.default(module.bias, _l(r0, 0, [64, 3072], [3072, 1], 0), module.weight)
    r2 = aten.view.default(_l(r1, 0, [64, 768], [768, 1], 0), [1, 64, 768])
    op0 = _pick(r2, 0)  # step 0
    return {"out0": _out(op0, [1, 64, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    k, n = int(params['k']), int(params['n'])
    w = module.weight.detach().reshape(k, n).double()
    b = module.bias.detach().reshape(n).double() if params['bias'] else w.new_zeros(n)
    peak = b.abs().max()
    exponent = int(torch.frexp(peak)[1]) if peak > 0 else 0
    scale = 2.0 ** ((exponent * 3) // 4)
    w = torch.nn.functional.pad(w, (0, (-n) % 128)).reshape(k, -1, 128).permute(1, 0, 2)
    b = torch.nn.functional.pad(b / scale, (0, (-n) % 128)).reshape(-1, 1, 128)
    return {'w': torch.cat((w.new_full((1, 128), scale), torch.cat((b, w), dim=1).reshape(-1, 128), w.new_zeros((1, 128)))).float()}
