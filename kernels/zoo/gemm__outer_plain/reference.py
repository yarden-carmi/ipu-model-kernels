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
    r0 = aten.conv2d.default(_v(ins[0], [1, 144, 14, 14], [28224, 196, 14, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 48, 14, 14], [9408, 196, 14, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 48, 14, 14])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Fold optional batch normalization and quantize short tap groups independently."""
    n, k = int(params["n"]), int(params["k"])
    if hasattr(module, "op1_running_var"):
        scale_bn = module.op1_weight.detach().double() / torch.sqrt(module.op1_running_var.detach().double() + 1e-5)
        weight = module.op0_weight.detach().reshape(n, k).double() * scale_bn[:, None]
        bias = module.op1_bias.detach().double() - module.op1_running_mean.detach().double() * scale_bn
    else:
        weight = module.weight.detach().reshape(n, k)
        bias = module.bias.detach().reshape(n) if params["bias"] else weight.new_zeros(n)
    block = 1
    blocks = torch.nn.functional.pad(weight, (0, (-k) % block)).reshape(n, -1, block)
    blocks = torch.nn.functional.pad(blocks, (0, 128 - block))
    bias_rows = bias[:, None, None].expand(n, 1, 128)
    rows = torch.cat((bias_rows, blocks) if params["bias"] else (blocks, bias_rows), dim=1)
    exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
    local = torch.frexp(rows.abs())[1]
    step = torch.ldexp(torch.ones_like(rows), torch.maximum(local - 5, exponent - 7))
    coarse = torch.round(rows / step) * step
    if k > 72 and params["bias"]:
        rows = torch.cat((coarse[:, :1], (rows - coarse)[:, :1], rows[:, 1:]), dim=1)
    elif k > 72:
        rows = torch.cat((rows, rows[:, -1:]), dim=1)
    elif params["bias"]:
        rows = torch.stack((coarse, rows - coarse), dim=2).reshape(n, -1, 128)
    else:
        rows = torch.stack((coarse[:, :-1], (rows - coarse)[:, :-1]), dim=2).reshape(n, -1, 128)
        rows = torch.cat((rows, bias_rows, bias_rows), dim=1)
    return {"w": rows.reshape(-1, 128).float()}
