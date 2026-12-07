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
    r0 = aten.linear.default(_v(ins[0], [2, 512, 256], [131072, 256, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [2, 512, 256])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params["n"]), int(params["k"])
    weight = module.weight.detach().reshape(n, k).double()
    bias = module.bias.detach().reshape(n).double() if params["bias"] else weight.new_zeros(n)
    blocks = torch.nn.functional.pad(weight, (0, (-k) % 128)).reshape(n, -1, 128)
    aligned = int(params["in0_d1"]) == int(params["out0_d1"]) and int(params["in0_d1"]) % 128 == 0 and k % 128 == 0
    if aligned and k >= 512 and n % 128 == 0:
        bias_blocks = bias.reshape(-1, 128).flip(1).unsqueeze(1)
        grouped = torch.cat((bias_blocks, blocks.reshape(n // 128, -1, 128)), dim=1)
        rows = grouped.reshape(-1, 128)
        return {"w": torch.nn.functional.pad(rows, (0, 0, 0, 2 + n - n // 128)).float()}
    peak = bias.abs().max()
    exponent = int(torch.frexp(peak)[1]) if peak > 0 else 0
    scale = 2.0 ** ((exponent * 3) // 4)
    bias_rows = weight.new_zeros(n, 1, 128)
    if aligned:
        scale = 1.0  # The aligned-tile path broadcasts bias directly from R0.
    bias_rows[:, 0, 0] = bias / scale
    rows = torch.cat((bias_rows, blocks), dim=1).reshape(-1, 128)
    # A guard row permits the pipelined last store to preload its successor.
    return {"w": torch.cat((weight.new_full((1, 128), scale), rows, weight.new_zeros(1, 128))).float()}
