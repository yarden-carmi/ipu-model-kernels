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
    r0 = aten.linear.default(_v(ins[0], [1, 1814, 384], [696576, 384, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 1814, 384])}
# ---- end of the frozen reference ----


def fold(module, **params):
    k, n = int(params["k"]), int(params["n"])
    scale = 0.125 if k == 384 and n == 384 and int(params["m"]) == 32 else 1.0
    weight = (module.weight if hasattr(module, "weight") else module.op0_weight).detach()
    weight = (weight.transpose(0, 1) if tuple(weight.shape) == (k, n) and k != n else weight.reshape(n, k)) * scale
    bias = (module.bias if hasattr(module, "bias") else module.op0_bias).detach().reshape(n) * scale if params["bias"] else weight.new_zeros(n)
    if hasattr(module, "op1_lambda1"):
        factor = module.op1_lambda1.detach().reshape(n)
        weight = weight * factor[:, None]
        bias = bias * factor
    rows = torch.nn.functional.pad(weight.double(), (0, (-k) % 128)).reshape(-1, 128)
    exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
    high = torch.ldexp(torch.ldexp(rows, 5 - exp).round(), exp - 5)
    residual = rows - high
    rexp = torch.frexp(residual.abs().amax(dim=-1, keepdim=True))[1]
    low = torch.ldexp(torch.ldexp(residual, 5 - rexp).round(), rexp - 5)
    rows = torch.stack((high, low, residual - low), dim=1).reshape(-1, 128).float()
    b = bias.double().reshape(n, 1)
    be = torch.frexp(b.abs())[1]
    bh = torch.ldexp(torch.ldexp(b, 5 - be).round(), be - 5)
    br = b - bh
    bre = torch.frexp(br.abs())[1]
    bl = torch.ldexp(torch.ldexp(br, 5 - bre).round(), bre - 5)
    biases = torch.nn.functional.pad(torch.stack((bh, bl, br - bl), dim=1).reshape(3*n, 1).float(), (0, 127))
    return {"w": rows.contiguous(), "b": biases.contiguous()}
