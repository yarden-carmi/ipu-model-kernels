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
    r0 = aten.conv2d.default(_v(ins[0], [1, 3, 480, 640], [921600, 307200, 640, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 32, 480, 640], [9830400, 307200, 640, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 0.001, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 32, 480, 640])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
    cin, cout, groups = (params[k] for k in ('cin', 'cout', 'groups'))
    bias = getattr(module, 'op0_bias', getattr(module, 'bias_vec', getattr(module, 'bias', None)))
    bias = weight.new_zeros(cout) if bias is None else bias.detach().double()
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() / torch.sqrt(module.op1_running_var.double() + 0.001)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale

    co, ci, kh, kw = weight.shape
    chunks = (co + 127) // 128
    taps = weight.permute(3, 2, 1, 0).reshape(kh * kw * ci, co)
    rows = torch.cat((bias[None, :], taps), dim=0)
    rows = torch.nn.functional.pad(rows, (0, chunks * 128 - co))
    rows = rows.reshape(-1, chunks, 128).transpose(0, 1)
    _, elem_exp = torch.frexp(rows.abs())
    _, peak_exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    quantum = torch.exp2(torch.maximum(elem_exp, peak_exp - 2).double() - 5)
    high = rows.sign() * torch.floor(rows.abs() / quantum + 0.5) * quantum
    low = rows - high
    _, e = torch.frexp(low.abs())
    _, p = torch.frexp(low.abs().amax(dim=-1, keepdim=True))
    q = torch.exp2(torch.maximum(e, p - 2).double() - 5)
    mid = low.sign() * torch.floor(low.abs() / q + 0.5) * q
    low = low - mid
    _, e = torch.frexp(low.abs())
    _, p = torch.frexp(low.abs().amax(dim=-1, keepdim=True))
    q = torch.exp2(torch.maximum(e, p - 2).double() - 5)
    mid2 = low.sign() * torch.floor(low.abs() / q + 0.5) * q
    return {'weights': torch.stack((high, mid, mid2, low - mid2), dim=2).reshape(-1, 128)}
