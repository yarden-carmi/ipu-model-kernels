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
    r0 = aten.conv2d.default(_v(ins[0], [1, 256, 32, 32], [262144, 1024, 32, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 96, 32, 32], [98304, 1024, 32, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 96, 32, 32])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Pack each channel's bias and padded weight blocks as two FP8 digits."""
    n, k = params['n'], params['k']
    source = getattr(module, 'op0_weight', getattr(module, 'weight', None))
    weight = source.detach().double().reshape(n, k)
    source_bias = getattr(module, 'op0_bias', getattr(module, 'bias', None))
    bias = source_bias.detach().double().reshape(n) if params['bias'] and source_bias is not None else weight.new_zeros(n)
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    blocks = torch.nn.functional.pad(weight, (0, (-k) % 128)).reshape(n, -1, 128)
    compact = params['out0_d3'] <= 64 and k == 256
    if compact:
        import numpy as np

        # Tune the common normalization against the E1 coefficient grid.
        # Include the DC error so an almost-constant input does not compound
        # many small rounding errors into a biased dot product.
        gains = np.arange(1024, 2048, dtype=np.float64) / 1024
        if params['out0_d3'] <= 32:
            increments = np.unique(np.ldexp(np.arange(64, 128)[None, :] / 64, np.arange(-10, 0)[:, None]))
            gains = np.r_[1., 1. + increments]

        def quant_e1(values):
            grid = np.ldexp(1.0, np.frexp(np.max(np.abs(values), axis=-1, keepdims=True))[1] - 7)
            return np.sign(values) * np.minimum(np.floor(np.abs(values) / grid + 0.5), 127) * grid

        selected = []
        for block in blocks.cpu().numpy():
            trial = block[None] / gains[:, None, None]
            halves = trial.reshape(-1, 4, 64)
            err = (quant_e1(halves) - halves).reshape(-1, 256) * gains[:, None]
            score = np.sum(err**2, axis=-1) + np.sum(err, axis=-1)**2 + 2 * np.max(np.abs(err), axis=-1)**2
            if params['out0_d3'] > 32:
                mag = np.abs(halves)
                peak = np.frexp(mag.max(axis=-1, keepdims=True))[1] - 1
                exp = np.maximum(np.frexp(mag)[1] - 1, peak - 2)
                grid = np.ldexp(1., exp - 5)
                rounded = np.minimum(np.floor(mag / grid + 0.5) * grid, np.ldexp(63., peak - 5))
                err2 = (np.sign(halves) * rounded - halves).reshape(-1, 256) * gains[:, None]
                score += 3 * (np.sum(err2**2, axis=-1) + np.sum(err2, axis=-1)**2 + 2 * np.max(np.abs(err2), axis=-1)**2)
            selected.append(gains[score.argmin()])
        gain = weight.new_tensor(selected)
        blocks = blocks / gain[:, None, None]
        bias = bias / gain
    rows = torch.cat((bias[:, None, None].expand(-1, 1, 128), blocks), dim=1)
    _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    grid = torch.ldexp(torch.ones_like(rows[..., :1]), exponent - 4)
    high = (rows / grid).round() * grid
    low = rows - high
    if compact:
        tail = torch.nn.functional.pad(rows[:, -1, 64:], (0, 64))
        head = torch.nn.functional.pad(rows[:, -1, :64], (64, 0))
        first_head = torch.nn.functional.pad(rows[:, 1, :64], (64, 0))
        first_tail = torch.nn.functional.pad(rows[:, 1, 64:], (0, 64))
        digits = torch.stack((rows[:, 0], first_head, first_tail), dim=1)
        gain_hi = (gain * 64).round() / 64
        gain_digits = torch.stack((gain_hi, gain - gain_hi), dim=1)[..., None].expand(-1, -1, 128)
        if params['out0_d3'] <= 32:
            gain_digits = (gain - 1)[:, None, None].expand(-1, 1, 128)
        return {'coeff': torch.cat((digits, tail[:, None], head[:, None], gain_digits), dim=1).reshape(-1, 128)}
    return {'coeff': torch.stack((high, low), dim=2).reshape(-1, 128)}
