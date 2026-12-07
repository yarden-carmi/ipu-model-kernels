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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    op1 = r_(op1, "s0")  # stored
    r0 = aten.add_.Tensor(_v(op1, [1, 64, 56, 56], [200704, 3136, 56, 1], 0), _v(ins[1], [1, 64, 56, 56], [200704, 3136, 56, 1], 0))
    op2 = _pick(r0, 0)  # step 1
    r0 = aten.relu_.default(_v(op2, [1, 64, 56, 56], [200704, 3136, 56, 1], 0))
    op3 = _pick(r0, 0)  # step 1
    return {"out0": _out(op3, [1, 64, 56, 56])}
# ---- end of the frozen reference ----


def fold(module, **params):
    scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
    weight = module.op0_weight.double() * scale[:, None, None, None]
    bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    if params['s0_bias'] and getattr(module, 'op0_bias', None) is not None:
        bias += module.op0_bias.double() * scale
    co, ci, kh, kw = weight.shape
    panel = min(ci, 32 if kw == 3 else 128)
    taps = weight.transpose(1, 2).reshape(co, kh * (ci // panel), panel * kw)
    taps = torch.nn.functional.pad(taps, (0, 128 - panel * kw))
    rows = torch.cat((bias[:, None, None].expand(-1, 1, 128), taps), dim=1)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    low = rows - high
    pair = torch.stack((high, low), dim=2)
    if params['s0_stride'] == 2:
        _, exp = torch.frexp(low.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 6)
        middle = (low / step).round().clamp(-63, 63) * step
        triple = torch.stack((high, middle, low - middle), dim=2)
        pair = torch.cat((pair[:, :1].flatten(1, 2), triple[:, 1:].flatten(1, 2)), dim=1)
    return {'weights': pair.reshape(-1, 128)}
