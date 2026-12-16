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
    r0 = aten.add.Tensor(_v(ins[0], [1, 12, 512, 512], [3145728, 262144, 512, 1], 0), module.op0_const0)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 12, 512, 512])}
# ---- end of the frozen reference ----


def fold(module, **params):
    # the row operand: op0_const0[d0, d3] for every row of one (d0, chunk of d3 along the lanes), rows in in0's
    # order: d1 outer, then d0, then d2, the chunk innermost.
    n, c, h, w = (params[f"in0_d{i}"] for i in range(4))
    chunks = (w + 127) // 128
    const = module.op0_const0.to(torch.float32)
    const = const.reshape([1] * (4 - const.dim()) + list(const.shape))
    # the constant's trailing [h, w] block, broadcast over the piece's n and c
    const = const[..., :h, :w].expand(n, c, h, w)
    const = torch.nn.functional.pad(const, (0, chunks * 128 - w))
    operand = const.permute(1, 0, 2, 3).contiguous()  # d1 outer, then d0, d2, chunk
    return {"operand": operand.reshape(-1, 128)}
