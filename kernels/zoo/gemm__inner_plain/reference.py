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
    r0 = aten.linear.default(_v(ins[0], [4, 16, 240], [3840, 240, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [4, 16, 720])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Store each weight chunk and bias as coarse and residual planes."""
    k, n = int(params["k"]), int(params["n"])
    raw = module.weight.detach()
    weight = raw.T.contiguous() if k != n and tuple(raw.shape) == (k, n) else raw.reshape(n, k)
    def planes(rows):
        rows = rows.double()
        exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
        coarse = torch.ldexp(torch.ldexp(rows, 5 - exp).round(), exp - 5)
        return torch.stack((coarse, rows - coarse), dim=-2).reshape(-1, 128).float()
    padded = torch.nn.functional.pad(weight, (0, (-k) % 128))
    result = {"w": planes(padded.reshape(n, -1, 128))}
    if params["bias"]:
        rows = int(params["in0_d1"])
        if rows < 128 and 128 % rows == 0:
            values = module.bias.detach().repeat_interleave(rows)
            values = torch.nn.functional.pad(values, (0, (-values.numel()) % 128))
            result["b"] = planes(values.reshape(-1, 128))
            result["b"] = torch.nn.functional.pad(result["b"], (0, 0, 0, n * 2 - result["b"].shape[0]))
        else:
            result["b"] = planes(module.bias.detach().reshape(n, 1).expand(-1, 128))
    return result
