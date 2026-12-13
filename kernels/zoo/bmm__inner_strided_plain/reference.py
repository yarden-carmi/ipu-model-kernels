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
    r0 = aten.matmul.default(_v(ins[0], [1, 8, 64, 64], [32768, 64, 512, 1], 0), _v(ins[1], [1, 8, 64, 64], [32768, 4096, 1, 64], 0))
    op0 = _pick(r0, 0)  # step 0
    op0 = r_(op0, "s0")  # stored
    r0 = aten.mul.Tensor(_v(op0, [1, 8, 64, 64], [32768, 4096, 64, 1], 0), 1.0)
    op1 = _pick(r0, 0)  # step 1
    op1 = r_(op1, "s1")  # stored
    r0 = aten.add.Tensor(_v(op1, [1, 8, 64, 64], [32768, 4096, 64, 1], 0), module.op2_const0)
    op2 = _pick(r0, 0)  # step 2
    op2 = r_(op2, "s2")  # stored
    r0 = aten.add.Tensor(_v(op2, [1, 8, 64, 64], [32768, 4096, 64, 1], 0), module.op3_const0)
    op3 = _pick(r0, 0)  # step 3
    return {"out0": _out(op3, [1, 8, 64, 64])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n = params["s0_n"]
    mask = torch.zeros(1, 128, dtype=torch.uint8)
    for lane in range(n):
        mask[0, lane // 8] |= 1 << (lane % 8)
        lane2 = lane + n
        mask[0, 16 + lane2 // 8] |= 1 << (lane2 % 8)
    mask[0, 32:48] = 255
    mask[0, -1] = 1  # Fix the row scale at zero.
    exponent, mantissa = ((mask >> 5) & 3).double(), (mask & 31).double()
    decoded = torch.where(exponent < 3, (1 + mantissa / 32) * torch.exp2(-exponent), mantissa / 128)
    return {"masks": torch.where(mask >= 128, -decoded, decoded),
            "bias": (module.op2_const0 + module.op3_const0).reshape(
        params["out0_d0"], params["out0_d1"], params["out0_d2"] // 2, 128
    ).contiguous()}
