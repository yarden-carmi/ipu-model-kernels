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
    r0 = aten.linear.default(_v(ins[0], [4, 256, 144], [36864, 144, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.silu.default(_v(op0, [4, 256, 288], [73728, 288, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [4, 256, 288])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params["n"]), int(params["k"])
    weight = module.weight.detach()
    if tuple(weight.shape) != (n, k) and tuple(weight.shape) == (k, n):
        weight = weight.transpose(0, 1)
    weight = weight.reshape(n, k)
    bias = module.bias.detach().reshape(n) if params["bias"] else weight.new_zeros(n)
    if params['act_out0'] == 'sigmoid':
        weight, bias = weight * 0.5, bias * 0.5 + 0.01
    w = torch.nn.functional.pad(weight, (0, (-k) % 128)).reshape(-1, 128)
    b = bias[:, None].expand(-1, 128)
    if params['act_out0'] == 'sigmoid':
        values = [-3, 3, -6, 0, 0, 0, 0, 0, 0]
    else:
        # Negative clamp and sub-bin offsets for the symmetric [-8, 8) table.
        eps = 0 if params['m'] == 1 else 2**-16
        span = 2 if params['m'] == 1 else 1
        values = [-7.9375 * span, -0.02734375 * span, 0.0078125 * span, 0.125, 0, 0, -eps, eps, 0.5]
    values += [2.875, 2 * 1.4426950408889634 - 2.875]
    guard = w.new_tensor(values)[:, None].expand(-1, 128)
    sample = torch.arange(128, device=w.device, dtype=w.dtype)
    offsets = ((sample // 8 + 0.5) / 16 - 0.5) / 8
    fine = ((sample % 8 + 0.5) / 8 - 0.5) / 128
    if params['m'] == 1 and params['act_out0'] != 'sigmoid':
        guard = guard.clone()
        guard[8] = 1 / (1024 if params['act_out0'] == 'silu' else 128)
    phases = ((sample[:8] + 0.5) / 8 - 0.5) / 1024 - 2**-12
    return {"w": w, "b": torch.cat((b, guard, offsets[None], fine[None], phases[:, None].expand(-1, 128)))}
