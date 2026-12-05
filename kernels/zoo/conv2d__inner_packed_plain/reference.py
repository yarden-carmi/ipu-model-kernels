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
    r0 = aten.conv2d.default(_v(ins[0], [1, 192, 16, 16], [49152, 256, 16, 1], 0), module.weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 64, 16, 16])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.weight.double()
    cout, cin = weight.shape[:2]
    bias = getattr(module, 'bias', None)
    bias = bias.double() if params['bias'] and bias is not None else weight.new_zeros(cout)
    p = 2 if cout % 128 else 1
    rows = []
    for b in range((p * cout + 127) // 128):
        row = weight.new_zeros(128)
        for half in range(p):
            lo = max(b * 128, half * cout)
            hi = min((b + 1) * 128, (half + 1) * cout)
            if lo < hi:
                row[lo - b * 128:hi - b * 128] = bias[lo - half * cout:hi - half * cout]
        rows.append(row)
        for y in range(3):
            for x in range(3):
                for half in range(p):
                    for c in range(cin):
                        row = weight.new_zeros(128)
                        lo = max(b * 128, half * cout)
                        hi = min((b + 1) * 128, (half + 1) * cout)
                        if lo < hi:
                            row[lo - b * 128:hi - b * 128] = weight[lo - half * cout:hi - half * cout, c, y, x]
                        rows.append(row)
    rows = torch.stack(rows)
    _, e = torch.frexp(rows.abs().amax(dim=1, keepdim=True))
    step = torch.exp2(e.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    return {'weights': torch.stack((high, rows - high), dim=1).reshape(-1, 128)}
