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
    r0 = aten.add.Tensor(module.static_beta, _v(ins[0], [1, 512, 2], [1024, 2, 1], 0))
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 512, 2])}
# ---- end of the frozen reference ----


def fold(module, **params):
    # the row operand: static_beta[d2] for every element of a row (rows = d0, d2, chunks of d1 along the lanes)
    n, c, h = (params[f"in0_d{i}"] for i in range(3))
    beta = torch.as_tensor(module.static_beta, dtype=torch.float32).reshape(-1)
    operand = beta[:h].reshape(1, 1, h, 1).expand(n, c, h, 1).reshape(n, c, h).permute(0, 2, 1)
    packed = torch.nn.functional.pad(operand.reshape(n * h, c), (0, (-c) % 128))
    flat = packed.reshape(-1, 128)
    masks = torch.zeros((flat.shape[0], 128), dtype=torch.uint8)
    for lane in range(128):
        masks[:, lane // 8] |= (flat[:, lane] != 0).to(torch.uint8) << (lane % 8)
    masks[:, 112:128] = 255
    exponent, mantissa = ((masks >> 5) & 3).double(), (masks & 31).double()
    decoded = torch.where(exponent < 3, (1 + mantissa / 32) * torch.exp2(-exponent), mantissa / 128)
    return {"operand": flat, "masks": torch.where(masks >= 128, -decoded, decoded)}
