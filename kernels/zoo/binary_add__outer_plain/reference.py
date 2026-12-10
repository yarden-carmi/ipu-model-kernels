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
    r0 = aten.add.Tensor(_v(ins[0], [1, 8, 64, 64], [32768, 4096, 64, 1], 0), module.op0_const0)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 8, 64, 64])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, c, h, w = (params[f"in0_d{i}"] for i in range(4))
    t = module.op0_const0
    # Full broadcast shape, then take one (d2,d3) plane: HW -> lanes d2 per d3 slice.
    full = torch.broadcast_to(t, (n, c, h, w))
    plane = full[0, 0]  # [d2, d3]
    # Input row order [0,3,1], lanes d2: rows indexed (d0, d3, d1); operand same for all d1.
    operand = plane.t().reshape(1, w, 1, h).expand(n, w, c, h)
    operand = torch.nn.functional.pad(operand, (0, (-h) % 128))
    return {"operand": operand.contiguous().reshape(-1, 128)}
