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
    r0 = aten.conv2d.default(_v(ins[0], [1, 96, 32, 32], [98304, 1024, 32, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 48, 32, 32], [49152, 1024, 32, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.silu_.default(_v(op1, [1, 48, 32, 32], [49152, 1024, 32, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 48, 32, 32])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Fold inference BN and encode horizontally masked taps."""
    import numpy as np

    weight = module.op0_weight.double()
    cout, gc, kh, kw = weight.shape
    conv_bias = getattr(module, 'op0_bias', None)
    bias = weight.new_zeros(cout) if conv_bias is None else conv_bias.double()
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() / (module.op1_running_var.double() + 1e-5).sqrt()
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
        weight = weight * scale[:, None, None, None]

    w, ow, stride, padding = (params[k] for k in ('w', 'out0_d3', 'stride', 'padding'))
    tiles = (ow + 127) // 128
    rows = np.empty((cout, tiles, 1 + gc * kh * kw, 128), dtype=np.float64)
    for tile in range(tiles):
        x = np.arange(128) % min(128, ow) + tile * 128
        ix = x[None, :] * stride + np.arange(gc * kh * kw)[:, None] % kw - padding
        rows[:, tile, 0] = bias.numpy()[:, None]
        rows[:, tile, 1:] = weight.reshape(cout, -1, 1).numpy() * ((0 <= ix) & (ix < w))

    def leading(values):
        exponent = np.frexp(np.max(np.abs(values), axis=-1, keepdims=True))[1] - 1
        step = np.exp2(exponent.astype(float) - 5)
        return np.sign(values) * np.minimum(np.floor(np.abs(values) / step + 0.5), 63) * step

    hi = leading(rows)
    remainder = rows - hi
    mid = leading(remainder)
    parts = np.stack((hi, mid, remainder - mid), axis=-2)
    if stride == 1 and w == 64 and gc == 1:
        return {'weights': np.concatenate((parts[:, :, 0, :2].reshape(cout, tiles, 2, 128),
            np.stack((hi[:, :, 1:], remainder[:, :, 1:]), axis=-2).reshape(cout, tiles, -1, 128)), axis=2).reshape(-1, 128)}
    if stride == 2 and w == 256 and params['groups'] == 1 and gc <= 3:
        values = rows[:, 0, 1:, 1].reshape(cout, gc, kh * kw)
        hi_values = leading(values)
        packed = np.zeros((cout, gc, 2, 128), dtype=np.float64)
        packed[:, :, 0, :kh * kw] = hi_values
        packed[:, :, 1, :kh * kw] = values - hi_values
        return {'weights': np.concatenate((parts[:, 0, 0], packed.reshape(cout, 2 * gc, 128)), axis=1).reshape(-1, 128)}
    taps = np.stack((hi[:, :, 1:], remainder[:, :, 1:]), axis=-2)
    if stride == 1 and w == 32 and params['groups'] == 1 and gc > 1 and (kh, kw) == (3, 3):
        # Scale each output channel to reduce the error of single-product
        # coefficients, then undo the scale in the output epilogue.
        values = weight.reshape(cout, gc, 9).numpy()
        gains = np.arange(512, 1024) / 512
        gain = np.empty(cout)
        paired = np.arange(gc) >= gc % 4
        paired &= (np.arange(gc) - gc % 4) % 4 == 0
        for c in range(cout):
            a = np.abs(values[c])[None] / gains[:, None, None]
            peak = a.copy()
            for i in (1, 4, 7):
                peak[:, :, i:i+2] = np.max(a[:, :, i:i+2], axis=2, keepdims=True)
            power = np.exp2(np.frexp(peak)[1] - 1.)
            grid = power / np.where(a >= power, 32, np.where(a >= power / 2, 64, 128))
            rounded = np.minimum(np.floor(a / grid + .5) * grid, 63 * power / 32)
            error = (rounded - a) * gains[:, None, None]
            error[:, :, 0] = 0
            error[:, paired, 8] = 0
            gain[c] = gains[np.argmin(np.sum(error**2, axis=(1, 2)))]
        v = values / gain[:, None, None]
        coeff = np.zeros((cout, gc, 8, 128))
        coeff[:, :, [0, 2, 3, 4, 5, 6], 0] = v[:, :, [0, 1, 3, 4, 6, 7]]
        coeff[:, :, [2, 4, 6], 1] = v[:, :, [2, 5, 8]]
        coeff[:, :, 0] = leading(coeff[:, :, 0])
        coeff[:, :, 1, 0] = v[:, :, 0] - coeff[:, :, 0, 0]
        step = np.exp2(np.frexp(np.abs(v[:, :, 7:9]).max(axis=-1))[1] - 6.)
        last = v[:, :, 8]
        grid = np.where(np.abs(last) >= 32 * step, step,
                        np.where(np.abs(last) >= 16 * step, step / 2, step / 4))
        high = np.sign(last) * np.clip(np.floor(np.abs(last) / grid + .5) * grid, 0, 63 * step)
        coeff[:, paired, 6, 1] = high[:, paired]
        coeff[:, paired, 7, 0] = (last - high)[:, paired]
        b = rows[:, 0, 0] / gain[:, None]
        b_hi = leading(b)
        scale = np.zeros((cout, 2, 128))
        scale[:, 0, 0] = np.floor(gain * 32) / 32
        scale[:, 1, 0] = gain - scale[:, 0, 0]
        return {'weights': np.concatenate((b_hi[:, None], (b-b_hi)[:, None],
                *(coeff[:, i, :8 if paired[i] else 7] for i in range(gc)), scale), axis=1).reshape(-1, 128)}
    packed = np.concatenate((
        parts[:, :, 0].reshape(cout, tiles, 3, 128),
        taps.reshape(cout, tiles, -1, 128),
    ), axis=2).reshape(-1, 128)
    if stride == 1 and w <= 128 and gc > 1:
        packed = np.pad(packed, ((0, 1), (0, 0)))
    return {'weights': packed}
