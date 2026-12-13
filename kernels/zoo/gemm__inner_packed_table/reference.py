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
    r0 = aten.conv2d.default(_v(ins[0], [1, 24, 28, 28], [18816, 784, 28, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 96, 28, 28], [75264, 784, 28, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.hardswish_.default(_v(op1, [1, 96, 28, 28], [75264, 784, 28, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 96, 28, 28])}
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
    pack = 4 if n <= 128 and params['out0_d3'] <= 32 and params['out0_d2'] % 4 == 0 else 1
    tiles = (pack * n + 127) // 128
    w = weight.new_zeros(tiles * 128, pack, k)
    for slot in range(pack):
        w[slot * n:(slot + 1) * n, slot] = weight
    w = torch.cat([w[tile * 128:(tile + 1) * 128, slot].T
                   for tile in range(tiles) for slot in range(pack)
                   if slot * n < (tile + 1) * 128 and (slot + 1) * n > tile * 128])
    b = torch.nn.functional.pad(bias.repeat(pack), (0, tiles * 128 - pack * n)).reshape(-1, 128)
    def split(x, bits=5):
        _, e = torch.frexp(x.abs().amax(dim=1, keepdim=True))
        step = torch.ldexp(torch.ones_like(x), e - bits)
        h = (x / step).round() * step
        rem = x - h
        _, e2 = torch.frexp(rem.abs().amax(dim=1, keepdim=True))
        step2 = torch.ldexp(torch.ones_like(rem), e2 - bits)
        h2 = (rem / step2).round() * step2
        return torch.stack((h, h2, rem - h2), dim=1).reshape(-1, 128)
    digits = []
    rem = w
    for _ in range(4):
        _, exponent = torch.frexp(rem.abs().amax(dim=1, keepdim=True))
        step = torch.ldexp(torch.ones_like(rem), exponent - 5)
        digit = (rem / step).round() * step
        digits.append(digit)
        rem = rem - digit
    rows = torch.stack(digits, dim=1).reshape(-1, 128)
    bound = {"hardsigmoid": -3.0, "hardswish": -3.0, "silu": -3.96875}
    return {"w": rows, "b": split(b), "neg": w.new_tensor(
        [bound[params["act_out0"]], 3.0, 1 / 6, 2.0**-127]
    )[:, None].expand(-1, 128)}
