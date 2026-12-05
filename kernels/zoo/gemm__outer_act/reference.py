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
    n, k = params['n'], params['k']
    weights = getattr(module, 'weight', getattr(module, 'op0_weight', None)).detach().double().reshape(n, k)
    source_bias = getattr(module, 'bias', getattr(module, 'op0_bias', None))
    bias = source_bias.detach().double().reshape(n) if source_bias is not None and params['bias'] else weights.new_zeros(n)
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() / torch.sqrt(module.op1_running_var.double() + 1e-5)
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
        weights = weights * scale[:, None]
    if params['m'] == 1 and k == 576 and n == 144:
        padded = torch.nn.functional.pad(weights, (0, (-k) % 128)).reshape(n, -1, 128)
        rows = padded
        exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
        step = torch.ldexp(torch.ones_like(exponent, dtype=rows.dtype), exponent - 4)
        high = torch.round(rows / step) * step
        packed = torch.stack((high, rows - high), dim=2).reshape(-1, 128)
        biases = torch.nn.functional.pad(bias, (0, (-n) % 128)).reshape(-1, 128)
        exp = torch.frexp(biases.abs().amax(dim=-1, keepdim=True))[1]
        step_b = torch.ldexp(torch.ones_like(exp, dtype=biases.dtype), exp - 4)
        hi_b = torch.round(biases / step_b) * step_b
        packed = torch.cat((torch.stack((hi_b, biases - hi_b), dim=1).reshape(-1, 128), packed))
        return {'coeff': torch.nn.functional.pad(packed, (0, 0, 0, ((n + 127) // 128) * (k + 1) * 2 - packed.shape[0]))}
    rows = torch.cat((bias[:, None], weights), dim=1).T
    rows = torch.nn.functional.pad(rows, (0, (-n) % 128)).reshape(k + 1, -1, 128).permute(1, 0, 2)
    exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
    step = torch.ldexp(torch.ones_like(exponent, dtype=rows.dtype), exponent - 5)
    high = torch.round(rows / step) * step
    return {'coeff': torch.stack((high, rows - high), dim=2).reshape(-1, 128)}
