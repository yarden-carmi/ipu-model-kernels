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
    r0 = aten.linear.default(_v(ins[0], [1, 1214, 768], [932352, 768, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.gelu.default(_v(op0, [1, 1214, 3072], [3729408, 3072, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 1214, 3072])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = params["n"], params["k"]
    if hasattr(module, "op1_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = module.bias.double().reshape(n) if params['bias'] else weight.new_zeros(n)
    if params['m'] == 1:
        groups = (n + 127) // 128
        w = torch.nn.functional.pad(weight, (0, 0, 0, groups * 128 - n)).reshape(groups, 128, k).transpose(1, 2)
        b = torch.nn.functional.pad(bias, (0, groups * 128 - n)).reshape(groups, 1, 128)
        rem = w
        digits = []
        for _ in range(2):
            _, exp = torch.frexp(rem.abs().amax(dim=-1, keepdim=True))
            step = torch.ldexp(torch.ones_like(exp, dtype=rem.dtype), exp - 6)
            hi = (rem / step).round() * step
            digits.append(hi)
            rem = rem - hi
        guard = weight.new_full((groups, 1, 128), -3.96875)
        return {'w': torch.cat((b, torch.stack(digits, dim=2).reshape(groups, 2*k, 128), guard), dim=1).reshape(-1, 128)}
    chunks = (k + 126) // 127
    rows = torch.nn.functional.pad(weight, (0, chunks * 127 - k)).reshape(n, chunks, 127)
    heads = weight.new_zeros(n, chunks, 1)
    heads[:, 0, 0] = bias
    rem = torch.cat((heads, rows), dim=-1)
    digits = []
    for _ in range(2):
        _, exp = torch.frexp(rem.abs().amax(dim=-1, keepdim=True))
        step = torch.ldexp(torch.ones_like(exp, dtype=rem.dtype), exp - 6)
        hi = (rem / step).round() * step
        digits.append(hi)
        rem = rem - hi
    packed = torch.stack(digits, dim=2).reshape(-1, 128)
    guards = weight.new_tensor([3, -3, -3.5, -1/64, 1/65536, 1/32768])[:, None].expand(-1, 128)
    return {"w": torch.cat((guards, packed))}
