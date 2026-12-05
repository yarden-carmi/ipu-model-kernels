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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 128, 128], [1048576, 16384, 128, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 32, 128, 128])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.weight
    cout, cin, kh, kw = weight.shape
    if params['in0_d2'] < 128:
        h = params['in0_d2']
        padding = params['padding']
        rows = weight.new_zeros((cout, 1 + kh * kw * cin, 128))
        if getattr(module, 'bias', None) is not None:
            rows[:, 0, :] = module.bias[:, None]
        for x in range(kw):
            for y in range(kh):
                start = 1 + (x * kh + y) * cin
                lo = max(0, padding-y)
                hi = min(h, h + padding-y)
                rows[:, start:start+cin, lo:hi] = weight[:, :, y, x, None]
        return {'weights': rows}
    panels = (cin + 127) // 128
    rows = weight.new_zeros((cout, 1 + 2 * kh * kw * panels, 128))
    if getattr(module, 'bias', None) is not None:
        rows[:, 0, :] = module.bias[:, None]
    for x in range(kw):
        for y in range(kh):
            start = 1 + 2 * (x * kh + y) * panels
            for panel in range(panels):
                n = min(128, cin - panel * 128)
                values = weight[:, panel*128:panel*128+n, y, x]
                scale = torch.pow(2., torch.floor(torch.log2(values.abs().amax(dim=1, keepdim=True).clamp_min(1e-30))) - 5)
                hi = torch.sign(values) * torch.floor(values.abs() / scale + 0.5).clamp(max=63) * scale
                rows[:, start + panel*2, :n] = hi
                rows[:, start + panel*2+1, :n] = values - hi
    return {"weights": rows}
