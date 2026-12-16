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
    r0 = aten.matmul.default(_v(ins[0], [1, 1, 2, 1024], [2048, 2048, 1024, 1], 0), module.dynamic_alpha_fn)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.tanh.default(_v(op0, [1, 1, 2, 3], [6, 6, 3, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 1, 2, 3])}
# ---- end of the frozen reference ----


def fold(module, **params):
    # alpha [K, N] -> per output n, per 32-lane block c of K (its k values in lanes 0 to 31, zeros after): a row
    # of 128 weights, split into a coarse part (hi) and a remainder (rem), so each product is exact in the
    # input's format. Rows: (n, c, hi|rem).
    alpha = module.dynamic_alpha_fn.float()
    K, N = alpha.shape
    C = (K + 31) // 32
    w = torch.nn.functional.pad(alpha.t(), (0, C * 32 - K)).reshape(N * C, 32)
    w = torch.nn.functional.pad(w, (0, 96))
    _, exp = torch.frexp(w.abs().amax(dim=-1, keepdim=True))
    step = torch.ldexp(torch.ones_like(exp, dtype=w.dtype), exp - 3)
    hi = (w / step).round() * step
    rem = w - hi
    guard = torch.tensor([-3.0, 3.0])[:, None].expand(-1, 128).contiguous()
    return {"w": torch.stack((hi, rem), dim=1).reshape(-1, 128), "guard": guard}
