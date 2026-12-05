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
    r0 = aten.conv2d.default(_v(ins[0], [1, 48, 64, 64], [196608, 4096, 64, 1], 0), module.weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 64, 64, 64])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.weight
    cout, cin, kh, kw = weight.shape
    bias = getattr(module, "bias", None) if params.get("bias", True) else None
    width = params["in0_d3"]
    if (kh == kw == 3 and params["padding"] == params["stride"] == 1
            and (cin <= 72 and cin % 8 == 0 or cin == 96 or 128 < cin <= 192 and cin % 24 == 0)
            and width in (16, 32, 64, 128)
            and params["in0_d2"] * width % 128 == 0):
        panel = 12 if cin % 12 == 0 else 8
        # Pack complete channels per scalar panel; retain the ABI row stride.
        rows = weight.new_zeros((cout, 1 + kh * kw * ((cin + 127) // 128), 128))
        if bias is not None:
            rows[:, 0] = bias[:, None]
        rows[:, 1:1 + cin // panel, :9 * panel] = weight.reshape(cout, -1, 9 * panel)
        return {"weights": rows.reshape(-1, 128)}
    blocks = (cin + 127) // 128
    padded = weight.new_zeros((cout, blocks * 128, kh, kw))
    padded[:, :cin] = weight
    rows = weight.new_zeros((cout, 1 + kh * kw * blocks, 128))
    rows[:, 1:] = padded.reshape(cout, blocks, 128, kh, kw).permute(0, 3, 4, 1, 2).reshape(cout, -1, 128)
    if bias is not None:
        rows[:, 0] = bias[:, None]
    return {"weights": rows.reshape(-1, 128)}
