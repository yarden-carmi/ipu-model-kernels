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
    r0 = aten.conv2d.default(_v(ins[0], [1, 3, 224, 224], [150528, 50176, 224, 1], 0), module.op0_weight, None, [2, 2], [3, 3])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 32, 112, 112], [401408, 12544, 112, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 32, 112, 112], [401408, 12544, 112, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 32, 112, 112])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Fuse batch normalization and split coefficient panels into NX8 digits."""
    w = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
    bias = getattr(module, 'op0_bias', getattr(module, 'bias', None))
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        shift = module.op1_bias.double() - module.op1_running_mean.double() * scale
        bias = shift if bias is None else shift + bias.double() * scale
        w = w * scale[:, None, None, None]
    pack = 2 if params['out0_d3'] <= 64 else 1
    wide = pack == 1 and params['stride'] == 2
    taps = w.flatten(1).repeat_interleave(2 if wide else 1, dim=1)
    panels = torch.nn.functional.pad(taps, (0, -taps.shape[1] % 128))
    panels = panels.reshape(w.shape[0], -1, 128)
    if bias is None:
        bias = w.new_zeros(w.shape[0])
    bias = bias.double()[:, None, None].expand(-1, 1, 128)

    def split(rows):
        parts = []
        for _ in range(1):
            _, e = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            bits = 7 if wide else 6
            limit = (1 << bits) - 1
            step = torch.exp2(e.double() - bits)
            part = (rows / step).round().clamp(-limit, limit) * step
            parts.append(part)
            rows = rows - part
        return torch.stack((*parts, rows), dim=2).flatten(1, 2)

    weights = split(torch.cat((bias, panels), dim=1)).reshape(-1, 128)
    return {'weights': torch.cat((w.new_zeros(1, 128), weights))}
