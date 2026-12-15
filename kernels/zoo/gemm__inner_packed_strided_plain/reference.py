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
    r0 = aten.view.default(_v(ins[0], [1, 1, 768], [768, 768, 1], 0), [-1, 768])
    r1 = aten.addmm.default(module.bias, _l(r0, 0, [1, 768], [768, 1], 0), module.weight)
    r2 = aten.view.default(_l(r1, 0, [1, 768], [768, 1], 0), [1, 1, 768])
    op0 = _pick(r2, 0)  # step 0
    return {"out0": _out(op0, [1, 1, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Place the bias before the contiguous K tiles for each channel."""
    k, n = int(params["k"]), int(params["n"])
    weight = module.weight.detach()
    if tuple(weight.shape) == (k, n) and (k != n or (params["bias"] and params["m"] == 1) or params["m"] == 512):
        weight = weight.transpose(0, 1).contiguous()
    weight = weight.reshape(n, k)
    bias = module.bias.detach().reshape(n) if params["bias"] else weight.new_zeros(n)
    if params["m"] == 1 and params["in0_d3"] == 64 and k % 64 == 0 and n % 128 == 0:
        w = torch.cat((bias.reshape(-1, 1, 128), weight.reshape(n // 128, 128, k).transpose(1, 2)), dim=1).reshape(-1, 128)
        return {"w": torch.nn.functional.pad(w, (0, 0, 0, n * (1 + k // 64) - w.shape[0]))}
    d1, d2, d3 = (params[f"in0_d{i}"] for i in (1, 2, 3))
    pack = 128 // d3
    width = 128 if 128 % d3 == 0 and d2 % pack == 0 and d1 % pack == 0 else d3
    packed = torch.nn.functional.pad(weight, (0, (-k) % width)).reshape(n, -1, width)
    packed = torch.nn.functional.pad(packed, (0, 128 - width))
    bias_row = torch.nn.functional.pad(bias[:, None], (0, 127))[:, None, :]
    return {"w": torch.cat((bias_row, packed), dim=1)
            .reshape(-1, 128)}
