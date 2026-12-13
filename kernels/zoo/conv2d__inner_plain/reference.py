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
    weight = getattr(module, "op0_weight", getattr(module, "weight", None)).to(torch.float64)
    conv_bias = getattr(module, "op0_bias", getattr(module, "bias_vec", getattr(module, "bias", None)))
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
        native = np.zeros((1, 2 * (1 + kh * kw * cin), 128), dtype=values.dtype)
        native[:, 0] = hi[:, 0]
        native[:, 1] = values[:, 0] - hi[:, 0]
        begin = 2
        dynamic = native.copy()
        for pair in range(5):
            vals = np.zeros((cout, 128))
            for tap in range(2 * pair, min(9, 2 * pair + 2)):
                y, x = divmod(tap, kw)
                half = tap % 2 * cin
                vals[:, half:half+cin] = weight[:, :, y, x].numpy()
            delta = np.exp2(np.frexp(np.max(np.abs(vals), axis=-1, keepdims=True))[1] - 6.)
            _, exponents = np.frexp(np.abs(vals))
            row_exp = np.frexp(np.max(np.abs(vals), axis=-1, keepdims=True))[1]
            quantum = np.exp2(np.maximum(exponents, row_exp - 2) - 6.)
            coarse = np.clip(np.rint(vals / quantum) * quantum, -63 * delta, 63 * delta)
            for shift in (1, 2):
                narrow_exp = row_exp - shift
                narrow_step = np.exp2(np.maximum(exponents, narrow_exp - 2) - 6.)
                cap = 63 * np.exp2(narrow_exp - 6.)
                narrow_coarse = np.clip(np.rint(vals / narrow_step) * narrow_step, -cap, cap)
                coarse = np.where(((vals - narrow_coarse)**2).sum(-1, keepdims=True) <
                                  ((vals - coarse)**2).sum(-1, keepdims=True), narrow_coarse, coarse)
            # Compare the E1 and E2 grids for each paired weight row.
            quantum = delta / 2
            fine = np.sign(vals) * np.minimum(np.floor(np.abs(vals) / quantum + .5), 127) * quantum
            narrow = np.clip(np.rint(vals / (quantum / 2)), -127, 127) * (quantum / 2)
            use_narrow = ((vals - narrow)**2).sum(-1, keepdims=True) < ((vals - fine)**2).sum(-1, keepdims=True)
            fine = np.where(use_narrow, narrow, fine)
            if pair == 0:
                last_residual = (vals - fine)[:, :64]
            native[0, begin:begin+cout] = fine
            best = np.where(((vals - fine)**2).sum(-1, keepdims=True) <
                            ((vals - coarse)**2).sum(-1, keepdims=True), fine, coarse)
            dynamic[0, begin:begin+cout] = best
            if pair < 4:
                native[0, begin+cout:begin+2*cout] = vals - fine
                dynamic[0, begin+cout:begin+2*cout] = vals - best
                begin += 2 * cout
            else:
                native[0, begin:begin+cout, 64:] = 32 * last_residual
                # In the dynamic path the spare half of the ninth dot
                # carries the center tap's residual (pair 2, lower half).
                dynamic[0, begin:begin+cout, 64:] = 32 * dynamic[0, 2+5*cout:2+6*cout, :64]
        end = 2 + 9 * cout
        dyn = dynamic[0, :end+1]
        # Stage each dynamic row as two E2 digits. The kernel adds them
        # before packing to dynamic NX8; the handed tensors stay E1/E2.
        step = np.exp2(np.frexp(np.max(np.abs(dyn), axis=-1, keepdims=True))[1] - 6.)
        exps = np.frexp(np.abs(dyn))[1]
        quantum = np.maximum(step / 4, np.exp2(exps - 6.))
        high = np.clip(np.rint(dyn / quantum) * quantum, -63 * step, 63 * step)
        return {"weights": np.concatenate((native[:, :end], np.stack((high, dyn - high), axis=1).reshape(1, -1, 128)), axis=1)}
    if 2 <= cin <= 64 and cout <= 64:
        # Use otherwise padded output lanes for the scaled weight residual.
        end = 2 + kh * kw * cin
        packed = np.zeros((1, 2 * (1 + kh * kw * cin) + 3, 128), dtype=values.dtype)
        packed[:, 0] = hi[:, 0]
        packed[:, 1] = values[:, 0] - hi[:, 0]
        packed[:, 2:end, :64] = hi[:, 1:, :64]
        packed[:, 2:end, 64:] = 32 * (values[:, 1:, :64] - hi[:, 1:, :64])
        packed[:, end] = 1 / 32
        return {"weights": np.pad(packed, ((0, 0), (0, 3 + kh * kw * cin), (0, 0)))}
    if not (2 <= cin <= 64 and cout <= 64):
        mixed = 64 < cin <= 128 and kh * kw > 1
        if not mixed:
            return {"weights": values}
        result = np.zeros((blocks, 3 * (1 + kh * kw * cin) + 5, 128))
        if mixed:
            stream = [np.stack((hi[:, 0], values[:, 0] - hi[:, 0]), axis=1)]
            for tap in range(kh * kw):
                index = slice(1 + tap * cin, 1 + (tap + 1) * cin)
                chunk = values[:, index]
                if tap % 2:
                    high = hi[:, index]
                    chunk = np.stack((high, chunk - high), axis=2).reshape(blocks, -1, 128)
                stream.append(chunk)
            stream = np.concatenate((values.reshape(-1, 128), np.concatenate(stream, axis=1).reshape(-1, 128)))
        else:
            stream = values.reshape(-1, 128)
        result.reshape(-1, 128)[:len(stream)] = stream
        return {"weights": result}
