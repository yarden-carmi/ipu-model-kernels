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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 64, 56, 56])}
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
    if cin == cout == 64 and kh == kw == 3:
        packed = np.zeros((1, 2 * (1 + kh * kw * cin), 128), dtype=values.dtype)
        packed[:, 0] = hi[:, 0]
        packed[:, 1] = values[:, 0] - hi[:, 0]
        begin = 2
        native = packed.copy()
        precise = packed.copy()
        last_residual = None
        for pair in range(5):
            vals = np.zeros((cout, 128))
            for tap in range(2 * pair, min(9, 2 * pair + 2)):
                y, x = divmod(tap, kw)
                half = tap % 2 * cin
                vals[:, half:half+cin] = weight[:, :, y, x].numpy()
            delta = np.exp2(np.frexp(np.max(np.abs(vals), axis=-1, keepdims=True))[1] - 6.)
            coarse = np.sign(vals) * np.minimum(np.floor(np.abs(vals) / delta + .5), 63) * delta
            if pair == 3:
                _, exponents = np.frexp(np.abs(vals))
                row_exp = np.frexp(np.max(np.abs(vals), axis=-1, keepdims=True))[1]
                quantum = np.exp2(np.maximum(exponents, row_exp - 2) - 6.)
                coarse = np.sign(vals) * np.floor(np.abs(vals) / quantum + .5) * quantum
            # The e1 path uses the finer native weight grid.
            quantum = delta / 2
            fine = np.sign(vals) * np.minimum(np.floor(np.abs(vals) / quantum + .5), 127) * quantum
            best = fine.copy()
            if pair in (0, 3):
                # Reduce DC error separately for each tap when omitting its
                # standalone residual. Prefer adjustments nearest a tie.
                for channel in range(cout):
                    step = quantum[channel, 0]
                    for offset in (0, 64):
                        row = best[channel, offset:offset + 64]
                        err = vals[channel, offset:offset + 64] - row
                        count = int(np.rint(0.5 * err.sum() / step))
                        direction = np.sign(count)
                        eligible = np.flatnonzero(np.abs(row + direction * step) <= 127 * step)
                        order = np.argsort(-direction * err[eligible])
                        row[eligible[order[:abs(count)]]] += direction * step
            precise[0, begin:begin+cout] = best
            if pair == 0:
                last_residual = (vals - best)[:, :64]
            native[0, begin:begin+cout] = fine
            packed[0, begin:begin+cout] = coarse
            if pair < 4:
                precise[0, begin+cout:begin+2*cout] = vals - best
                packed[0, begin+cout:begin+2*cout] = vals - coarse
                native[0, begin+cout:begin+2*cout] = vals - fine
                begin += 2 * cout
            else:
                # The ninth tap uses the same input pixel in both halves,
                # so its coarse weights and residual fit in one dot product.
                packed[0, begin:begin+cout, 64:] = (vals - coarse)[:, :64]
                precise[0, begin:begin+cout, :64] = vals[:, :64]
                # Match the 1/16-scaled top-left pixel in the upper lanes.
                precise[0, begin:begin+cout, 64:] = 16 * last_residual
        # Keep each format's paired matrices contiguous for the hot loop.
        end = 2 + 9 * cout
        return {"weights": np.concatenate((native[:, :end], packed[:, :end+1]), axis=1),
                "precise": precise[0, :end+2]}
    if 2 <= cin <= 64 and cout <= 64:
        # Use otherwise padded output lanes for the scaled weight residual.
        end = 2 + kh * kw * cin
        packed = np.zeros((1, 2 * (1 + kh * kw * cin) + 3, 128), dtype=values.dtype)
        packed[:, 0] = hi[:, 0]
        packed[:, 1] = values[:, 0] - hi[:, 0]
        packed[:, 2:end, :64] = hi[:, 1:, :64]
        packed[:, 2:end, 64:] = 32 * (values[:, 1:, :64] - hi[:, 1:, :64])
        packed[:, end] = 1 / 32
        return {"weights": packed, "precise": np.zeros((580, 128))}
    unpacked = np.stack((hi, values - hi), axis=-2).reshape(-1, 128)
    return {"weights": np.pad(unpacked, ((0, 3 * blocks), (0, 0))).reshape(blocks, -1, 128),
            "precise": np.zeros((580, 128))}
