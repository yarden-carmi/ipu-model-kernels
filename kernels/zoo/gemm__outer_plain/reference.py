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
    r0 = aten.conv2d.default(_v(ins[0], [1, 16, 56, 56], [50176, 3136, 56, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 16, 56, 56], [50176, 3136, 56, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 16, 56, 56])}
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
    if not params["bias"]:
        bias = torch.zeros_like(bias)
    padded = torch.nn.functional.pad(weight, (0, 0, 0, (-n) % 128))
    grouped = padded.reshape(-1, 128, k)
    peak = grouped.abs().amax(dim=1, keepdim=True)
    step = torch.ldexp(torch.ones_like(peak), torch.frexp(peak)[1] - 5)
    coarse = torch.round(grouped / step) * step
    residual = grouped - coarse
    step2 = torch.ldexp(torch.ones_like(peak), torch.frexp(residual.abs().amax(dim=1, keepdim=True))[1] - 5)
    fine = torch.round(residual / step2) * step2
    parts = torch.stack((coarse, fine, residual - fine), dim=3).reshape(-1, 3 * k)[:n]
    rows = torch.cat((bias[:, None], parts), dim=1).T
    rows = torch.nn.functional.pad(rows, (0, (-n) % 128))
    return {"w": rows.reshape(3 * k + 1, -1, 128).permute(1, 0, 2).reshape(-1, 128).float()}
