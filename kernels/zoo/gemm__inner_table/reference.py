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
    r0 = aten.linear.default(_v(ins[0], [1, 128, 256], [32768, 256, 1], 0), module.weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.silu.default(_v(op0, [1, 128, 560], [71680, 560, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 128, 560])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params["n"]), int(params["k"])
    weight = module.weight.detach()
    if tuple(weight.shape) != (n, k) and tuple(weight.shape) == (k, n):
        weight = weight.transpose(0, 1)
    weight = weight.reshape(n, k)
    bias = module.bias.detach().reshape(n) if params["bias"] else weight.new_zeros(n)
    if params['act_out0'] == 'sigmoid':
        weight, bias = weight * 0.5, bias * 0.5
    if n <= 8 and k <= 512:
        # One contiguous K tile per weight row, consumed by AGG.SUM.
        w = torch.nn.functional.pad(weight, (0, (-k) % 128)).reshape(-1, 128)
    else:
        w = torch.nn.functional.pad(weight, (0, 0, 0, (-n) % 128)).reshape(-1, 128, k).transpose(1, 2).reshape(-1, 128)
        if n >= 96 and 0 < n % 128 <= 64 and k % 128 == 0 and k <= 256:
            w = w.clone()
            tail = weight[n - n % 128:].reshape(-1, 128)
            start = (n // 128) * k
            w[start:start + tail.shape[0]] = tail
    b = torch.nn.functional.pad(bias, (0, (-n) % 128)).reshape(-1, 128)
    if params['act_out0'] == 'sigmoid':
        values = [-3, 3, -6, 0, 0, 0, 0, 0, 0]
    else:
        # Negative clamp and sub-bin offsets for the symmetric [-8, 8) table.
        values = [-7.9375, -0.02734375, 0.0078125, 0.125, 0, 0, -2**-16, 2**-16, 0.5]
    values += [2.875, 2 * 1.4426950408889634 - 2.875]
    guard = w.new_tensor(values)[:, None].expand(-1, 128)
    return {"w": w, "b": torch.cat((b, guard))}
