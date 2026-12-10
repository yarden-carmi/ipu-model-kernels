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
    r0 = aten.view.default(_v(ins[0], [1, 128, 768], [98304, 768, 1], 0), [-1, 768])
    r1 = aten.addmm.default(module.bias, _l(r0, 0, [128, 768], [768, 1], 0), module.weight)
    r2 = aten.view.default(_l(r1, 0, [128, 768], [768, 1], 0), [1, 128, 768])
    op0 = _pick(r2, 0)  # step 0
    return {"out0": _out(op0, [1, 128, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    k, n = int(params["k"]), int(params["n"])
    if hasattr(module, "op0_weight"):
        scale = module.op1_lambda1.detach().reshape(n).double()
        weight = module.op0_weight.detach().reshape(n, k).double() * scale[:, None]
        bias = module.op0_bias.detach().reshape(n).double() * scale if params["bias"] else weight.new_zeros(n)
    else:
        raw = module.weight.detach()
        if tuple(raw.shape) == (k, n):
            weight = raw.reshape(k, n).T.contiguous().double()
        else:
            weight = raw.reshape(n, k).double()
        bias = module.bias.detach().reshape(n).double() if params["bias"] else weight.new_zeros(n)
    width = int(params["in0_d3"])
    if width == 64 and int(params["in0_d2"]) % 2 == 0:
        width = 128
    phases = width if k % width else 1
    extent = ((k + phases - 1 + width - 1) // width) * width
    dots = torch.stack([
        torch.nn.functional.pad(weight, (phase, extent - k - phase))
        for phase in range(phases)
    ], dim=1).reshape(n, -1, width)
    dots = torch.nn.functional.pad(dots, (0, 128 - width))
    rows = torch.cat((bias[:, None, None].expand(n, 1, 128), dots), dim=1)
    exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
    high = torch.ldexp(torch.ldexp(rows, 6 - exp).round().clamp(-63, 63), exp - 6)
    residual = rows - high
    rexp = torch.frexp(residual.abs().amax(dim=-1, keepdim=True))[1]
    low = torch.ldexp(torch.ldexp(residual, 6 - rexp).round().clamp(-63, 63), rexp - 6)
    packed = torch.stack([high, low], dim=-2).reshape(-1, 128).float()
    return {"w": packed}
