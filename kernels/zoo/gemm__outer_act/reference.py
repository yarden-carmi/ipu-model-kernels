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
    import types
    ins = tuple(t.clone() for t in ins)  # an in-place operation below writes on its own copies
    module = types.SimpleNamespace(**{k: v.clone() if hasattr(v, 'clone') else v
                                      for k, v in vars(module).items()})
    r0 = aten.conv2d.default(_v(ins[0], [1, 576, 1, 1], [576, 1, 1, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op0, [1, 144, 1, 1], [144, 1, 1, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 144, 1, 1])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Pack split bias and one coefficient row per reduction element."""
    n, k = params['n'], params['k']
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None))
    weight = weight.detach().double().reshape(n, k)
    bias = getattr(module, 'op0_bias', getattr(module, 'bias', None))
    bias = bias.detach().double().reshape(n) if params['bias'] and bias is not None else weight.new_zeros(n)
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale

    rows = torch.cat((bias[:, None], weight), dim=1)
    rows = torch.nn.functional.pad(rows, (0, 0, 0, (-n) % 128))
    rows = rows.reshape(-1, 128, k + 1).transpose(1, 2)
    bias_rows = rows[:, :1]
    exponent = torch.frexp(bias_rows.abs().amax(dim=-1, keepdim=True))[1]
    step = torch.ldexp(torch.ones_like(bias_rows[..., :1]), exponent - 4)
    coarse = (bias_rows / step).round() * step
    count = max(3 * n + 2, ((n + 127) // 128) * (k * (3 if k <= 32 else 1) + 2))
    if params['m'] == 1 and 32 < k <= 128 and 1 < n <= 128:
        exp = torch.frexp(weight.abs().amax(dim=-1, keepdim=True))[1]
        quantum = torch.ldexp(torch.ones_like(weight[:, :1]), exp - 4)
        high = (weight / quantum).round() * quantum
        rem = weight - high
        exp2 = torch.frexp(rem.abs().amax(dim=-1, keepdim=True))[1]
        quantum2 = torch.ldexp(torch.ones_like(rem[:, :1]), exp2 - 4)
        mid = (rem / quantum2).round() * quantum2
        packed = torch.stack((high, mid, rem - mid), dim=1).reshape(3 * n, k)
        coeff = torch.cat((coarse.reshape(1, 128), (bias_rows - coarse).reshape(1, 128),
                           torch.nn.functional.pad(packed, (0, 128 - k))), dim=0)
        return {'coeff': torch.nn.functional.pad(coeff, (0, 0, 0, count - coeff.shape[0]))}
    if k <= 32:
        weights = rows[:, 1:]
        exp = torch.frexp(weights.abs().amax(dim=-1, keepdim=True))[1]
        quantum = torch.ldexp(torch.ones_like(weights[..., :1]), exp - 4)
        high = (weights / quantum).round() * quantum
        remainder = weights - high
        exp2 = torch.frexp(remainder.abs().amax(dim=-1, keepdim=True))[1]
        quantum2 = torch.ldexp(torch.ones_like(remainder[..., :1]), exp2 - 4)
        mid = (remainder / quantum2).round() * quantum2
        weights = torch.stack((high, mid, remainder - mid), dim=2).reshape(-1, 3 * k, 128)
    else:
        weights = rows[:, 1:]
    if params['m'] == 1 and k == 576 and n == 144:
        last = torch.nn.functional.pad(weight[128:], (0, 64)).reshape(16, 5, 128).transpose(0, 1).reshape(80, 128)
        weights = weights.clone()
        weights[1, :80] = last
    coeff = torch.cat((coarse, bias_rows - coarse, weights), dim=1).reshape(-1, 128)
    return {'coeff': torch.nn.functional.pad(coeff, (0, 0, 0, count - coeff.shape[0]))}
