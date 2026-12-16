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
    r0 = aten.add.Tensor(_v(ins[0], [1, 512, 256], [131072, 256, 1], 0), module.weight)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 512, 256])}
# ---- end of the frozen reference ----


def fold(module, **params):
    # rows of the layout: (d0, d2, chunk of 64 d1 values); lanes 0..63 hold d1 within the chunk, 64..127 zero.
    # the operand is weight[d2] on every valid lane; the mask bits mark the valid lanes (d1 < in0_d1).
    n, c, h = (params[f"in0_d{i}"] for i in range(3))
    raw = module.weight if hasattr(module, "weight") else module.static_beta
    weight = torch.as_tensor(raw, dtype=torch.float32).reshape(-1)
    chunks = -(-c // 64)
    operand = weight[:h].reshape(1, h, 1, 1).expand(n, h, chunks * 64, 1).reshape(n, h, chunks * 64)
    valid = torch.zeros(chunks * 64)
    valid[:c] = 1.0
    operand = operand * valid.reshape(1, 1, chunks * 64)
    flat = operand.reshape(n * h * chunks, 64)
    flat = torch.nn.functional.pad(flat, (0, 64))
    vflat = torch.nn.functional.pad(valid.reshape(chunks, 64).repeat(n * h, 1), (0, 64))
    masks = torch.zeros((flat.shape[0], 128), dtype=torch.uint8)
    for lane in range(128):
        masks[:, lane // 8] |= (vflat[:, lane] != 0).to(torch.uint8) << (lane % 8)
    masks[:, 112:128] = 255
    exponent, mantissa = ((masks >> 5) & 3).double(), (masks & 31).double()
    decoded = torch.where(exponent < 3, (1 + mantissa / 32) * torch.exp2(-exponent), mantissa / 128)
    return {"operand": flat, "masks": torch.where(masks >= 128, -decoded, decoded)}
