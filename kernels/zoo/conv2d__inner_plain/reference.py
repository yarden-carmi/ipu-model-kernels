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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 8, 8], [4096, 64, 8, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 64, 8, 8])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = getattr(module, 'weight', getattr(module, 'op0_weight', None)).to(torch.float64)
    cout, cin, kh, kw = weight.shape
    bias = getattr(module, 'bias', getattr(module, 'op0_bias', None))
    bias = bias.to(torch.float64) if bias is not None else weight.new_zeros(cout)
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.to(torch.float64) / torch.sqrt(module.op1_running_var.to(torch.float64) + 1e-5)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.to(torch.float64) + (bias - module.op1_running_mean.to(torch.float64)) * scale
    rows = weight.new_zeros((cout, 1 + cin * kh * kw, 128))
    rows[:, 1:] = weight.reshape(cout, -1, 1)
    width = params['in0_d3']
    for x in range(kw):
        dx = x - params['padding']
        if dx < 0:
            rows[:, 1+x::kw, :min(-dx,128)] = 0
        elif dx > 0 and width <= 128:
            rows[:, 1+x::kw, max(0,width-dx):] = 0
    rows[:, 0] = bias[:, None]
    maximum = rows.abs().amax(dim=-1, keepdim=True)
    step = torch.where(maximum > 0, torch.pow(2.0, torch.floor(torch.log2(maximum.clamp_min(1e-300))) - 5), 1.0)
    high = torch.round(rows / step).clamp(-63,63) * step
    return {"weights": torch.stack((high, rows - high), dim=2).reshape(cout, -1, 128)}
