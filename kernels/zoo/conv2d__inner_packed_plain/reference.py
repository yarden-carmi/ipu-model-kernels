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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 64, 64], [262144, 4096, 64, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 64, 64, 64])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.weight
    cout, cin, kh, kw = weight.shape
    seed = weight.new_zeros((cout, 1, 128))
    if params.get("bias"):
        seed[:, 0] = module.bias.reshape(-1, 1)
    if params["in0_d3"] == 8 or params["stride"] == 2:
        taps = weight.reshape(cout, -1)
        cap = 128
    elif params["in0_d3"] >= 64:
        taps = weight[:, :, [0, 2, 1], :].reshape(cout, -1)
        cap = 126
    else:
        taps = weight.permute(0, 2, 1, 3).reshape(cout, -1)
        cap = 126
    rows = [torch.nn.functional.pad(p, (0, 128 - p.shape[1]))
            for p in taps.split(cap, dim=1)]
    if params["in0_d3"] >= 64 and params["stride"] == 1:
        # Keep the seed in a spare lane of the first 126-tap panel.
        rows[0][:, 127] = seed[:, 0, 0]
        packed = torch.stack(rows, dim=1)
    else:
        packed = torch.cat((seed, torch.stack(rows, dim=1)), dim=1)
    packed = packed.reshape(-1, 128)
    if params["in0_d3"] >= 64 and params["stride"] == 1:
        # The output store fetches the first panel of the next channel.
        packed = torch.cat((packed, weight.new_zeros((1, 128))))
    return {"weights": packed,
            "zero": weight.new_zeros((1, 128))}
