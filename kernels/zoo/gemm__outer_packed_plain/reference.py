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
    r0 = aten.linear.default(_v(ins[0], [1, 32, 384], [12288, 384, 1], 0), module.weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([module.op1_const0, _v(op0, [1, 6, 32, 64], [12288, 2048, 64, 1], 0)], -2)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 6, 32, 64])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.weight.detach().double()
    n, k = weight.shape
    if (not params['bias'] and params['in0_d0'] == 1 and params['in0_d1'] <= 64
            and k % 2 == 0 and k >= 4 and n % 128 == 0
            and params['out0_d3'] == 64 and params['out0_d2'] % 2 == 0):
        rows = weight.reshape(n // 128, 128, k).permute(0, 2, 1)
        packed = rows.reshape(-1, 128).float()
        size = max(n * 2 * ((k + 127) // 128), ((n + 127) // 128) * 2 * k)
        return {'w': torch.nn.functional.pad(packed, (0, 0, 0, size - packed.shape[0]))}
    def planes(rows):
        exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
        coarse = torch.ldexp(torch.ldexp(rows, 5 - exp).round(), exp - 5)
        return torch.stack((coarse, rows - coarse), dim=-2).reshape(-1, 128).float()
    padded = torch.nn.functional.pad(weight, (0, (-k) % 128))
    result = {"w": planes(padded.reshape(n, -1, 128))}
    if params["bias"]:
        result["b"] = planes(module.bias.detach().double()[:, None].expand(-1, 128))
    return result
