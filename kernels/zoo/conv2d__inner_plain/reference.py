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
    r0 = aten.conv2d.default(_v(ins[0], [1, 3, 224, 224], [150528, 50176, 224, 1], 0), module.op0_weight, None, [16, 16])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([module.op1_class_embedding, _v(op0, [1, 196, 768], [150528, 1, 196], 0)], 1)
    op1 = _pick(r0, 0)  # step 0
    op1 = r_(op1, "s0")  # stored
    r0 = aten.add.Tensor(_v(op1, [1, 197, 768], [151296, 768, 1], 0), module.op2_const0)
    op2 = _pick(r0, 0)  # step 1
    return {"out0": _out(op2, [1, 197, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.op0_weight
    cout, cin, kh, kw = weight.shape
    pad = (-cout) % 128
    blocks = (cout + pad) // 128
    # One vector per (output block, kernel y, input channel, kernel x).
    rows = torch.nn.functional.pad(weight.permute(2, 1, 3, 0), (0, pad))
    rows = rows.reshape(kh, cin, kw, blocks, 128).permute(3, 0, 1, 2, 4)
    rows = rows.reshape(-1, 128)
    weights = torch.cat((rows, rows.new_zeros(1, 128)))
    pos = module.op2_const0
    addends = torch.cat((pos[:, :1] + module.op1_class_embedding, pos[:, 1:]), dim=1)
    addends = torch.nn.functional.pad(addends, (0, pad)).reshape(-1, 128)
    return {"weights": weights, "addends": addends}
