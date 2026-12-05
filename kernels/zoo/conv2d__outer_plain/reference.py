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
    r0 = aten.conv2d.default(_v(ins[0], [1, 128, 28, 28], [100352, 784, 28, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 128, 28, 28], [100352, 784, 28, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 128, 28, 28])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.op0_weight.to(torch.float64)
    conv_bias = getattr(module, "op0_bias", None)
    bias_value = weight.new_zeros(weight.shape[0]) if conv_bias is None else conv_bias.to(torch.float64)
    if hasattr(module, "op1_running_var"):
        scale = module.op1_weight.to(torch.float64) / torch.sqrt(module.op1_running_var.to(torch.float64) + 1e-5)
        bias_value = module.op1_bias.to(torch.float64) + (bias_value - module.op1_running_mean.to(torch.float64)) * scale
        weight = weight * scale[:, None, None, None]
    cout, cin, kh, kw = weight.shape
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks * 128, cin, kh, kw))
    padded[:cout] = weight
    rows = weight.new_zeros((blocks, 1 + kh * kw * cin, 128))
    rows[:, 1:] = padded.reshape(blocks, 128, cin, kh, kw).permute(
        0, 3, 4, 2, 1
    ).reshape(blocks, kh * kw * cin, 128)
    bias = weight.new_zeros(blocks * 128)
    bias[:cout] = bias_value
    rows[:, 0] = bias.reshape(blocks, 128)
    import numpy as np
    values = rows.numpy()
    step = np.exp2(np.frexp(np.max(np.abs(values), axis=-1, keepdims=True))[1] - 6.)
    hi = np.sign(values) * np.minimum(np.floor(np.abs(values) / step + 0.5), 63) * step
    parts = np.stack((hi, values - hi), axis=-2)
    if cin == 128 and cout == 128 and params['in0_d2'] == 28 and params['in0_d3'] == 28 and kh == 3 and kw == 3 and params['stride'] == 1 and params['padding'] == 1:
        parts = parts.reshape(blocks, 1 + kh * kw * cin, 2, 128)
        values = values.reshape(blocks, 1 + kh * kw * cin, 128)
        parts[:, 4::4, 0] = values[:, 4::4]
        packed = np.concatenate((parts[:, :1].reshape(blocks, 2, 128), parts[:, 1:].reshape(blocks, kh * kw, cin // 4, 4, 2, 128)[:, :, :, (0, 0, 1, 1, 2, 2, 3), (0, 1, 0, 1, 0, 1, 0), :].reshape(blocks, -1, 128)), axis=1)
        result = np.zeros((blocks, 2 * (1 + kh * kw * cin), 128))
        result[:, :packed.shape[1]] = packed
        return {"weights": result}
    return {"weights": parts.reshape(blocks, -1, 128)}
