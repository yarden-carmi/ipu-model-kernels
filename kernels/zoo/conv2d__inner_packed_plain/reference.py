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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 64, 64], [262144, 4096, 64, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 32, 64, 64])}
# ---- end of the frozen reference ----


def fold(module, **params):
    if hasattr(module, 'weight'):
        weight = module.weight.to(torch.float64)
        bias_value = getattr(module, 'bias', None)
    else:
        scale = module.op1_weight.to(torch.float64) / torch.sqrt(
            module.op1_running_var.to(torch.float64) + 1e-5)
        weight = module.op0_weight.to(torch.float64) * scale[:, None, None, None]
        bias_value = module.op1_bias.to(torch.float64) - module.op1_running_mean.to(torch.float64) * scale
    cout, cin, kh, kw = weight.shape
    fast = (params['stride'] == 1 and params['in0_d2'] == params['out0_d2']
            and params['in0_d3'] == params['out0_d3'] <= 128)
    if fast and params['in0_d3'] in (16, 32, 64, 128):
        blocks = (cin + 31) // 32
        taps = weight.new_zeros((cout, kh, blocks * 32, kw))
        taps[:, :, :cin] = weight.permute(0, 2, 1, 3)
        taps = taps.reshape(cout, kh * blocks, 32 * kw)
    else:
        taps = weight.permute(0, 2, 3, 1).reshape(cout, kh * kw * cin, 1)
        if fast:
            w = params['in0_d3']
            x = torch.arange(w)[None, :] + torch.arange(kw)[:, None] - params['padding']
            mask = ((x >= 0) & (x < w))[None, None, :, None, :]
            taps = (taps.reshape(cout, kh, kw, cin, 1) * mask).reshape(cout, -1, w)
    rows = weight.new_zeros((cout, 1 + taps.shape[1], 128))
    rows[:, 1:, :taps.shape[-1]] = taps
    if bias_value is not None:
        rows[:, 0] = bias_value.to(torch.float64)[:, None]
    maximum = rows.abs().amax(dim=-1, keepdim=True)
    step = torch.where(maximum > 0, torch.pow(2.0, torch.floor(torch.log2(maximum.clamp_min(1e-300))) - 1), 1.0)
    high = torch.round(rows / step) * step
    digits = torch.stack((high, rows - high), dim=2).reshape(-1, 128)
    zero = rows.new_zeros((1, 128))
    return {"weights": torch.cat((zero, digits, zero))}
