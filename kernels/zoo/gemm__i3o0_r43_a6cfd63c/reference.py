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
    r0 = aten.linear.default(_v(ins[0], [4, 64, 192], [12288, 192, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [4, 64, 192])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Order scalar coefficients by the compacted panel traversal."""
    k, n = int(params["k"]), int(params["n"])
    weight = module.weight.detach().reshape(n, k)
    bias = module.bias.detach().reshape(n) if params["bias"] else weight.new_zeros(n)
    fast = (tuple(params[key] for key in ("in0_d0", "in0_d1", "in0_d2", "in0_d3",
                                          "k", "m", "out0_d0", "out0_d1"))
            == (4, 4, 64, 48, 192, 256, 4, 64))
    if not fast:
        padded = torch.nn.functional.pad(weight, (0, (-k) % 128)).reshape(n, -1, 128)
        return {"w": torch.cat((bias[:, None, None].expand(-1, 1, 128), padded), dim=1).reshape(-1, 128)}
    heads = int(params["in0_d1"])
    order = [h * 48 + f0 + 2*f1 + 4*f2 + 8*f3 + 16*f4 + 32*f5
             for f3 in range(2) for f2 in range(2) for f1 in range(2)
             for f4 in range(2) for f0 in range(2) for h in range(heads)
             for f5 in range(2-f4)]
    folded = weight.new_zeros((n, 256))
    folded[:, 256-k:] = weight[:, order]
    folded[:, 0] = bias
    rows = folded.reshape(-1, 128)
    # Keep the shared-exponent rounding residual in a separate row.
    _, exponent = torch.frexp(rows.abs().amax(dim=1, keepdim=True))
    _, local = torch.frexp(rows.abs())
    step = torch.ldexp(torch.ones_like(rows), torch.maximum(local, exponent - 2) - 6)
    high = torch.round(rows / step) * step
    # Rounding the largest value must not promote the high row's scale.
    limit = torch.ldexp(torch.full_like(rows, 1.96875), exponent - 1)
    high = high.clamp(-limit, limit)
    split = torch.stack((rows[::2], high[1::2], (rows - high)[1::2]), dim=1).reshape(-1, 128)
    return {"w": torch.nn.functional.pad(split, (0, 0, 0, 1))}
