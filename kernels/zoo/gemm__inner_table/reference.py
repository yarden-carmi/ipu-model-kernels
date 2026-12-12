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
    r0 = aten.linear.default(_v(ins[0], [1, 256, 768], [196608, 768, 1], 0), module.op0_weight, module.op0_bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.gelu.default(_v(op0, [1, 256, 768], [196608, 768, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    op1 = r_(op1, "s0")  # stored
    r0 = aten.layer_norm.default(_v(op1, [1, 256, 768], [196608, 768, 1], 0), [768], module.op2_weight, module.op2_bias, 1e-12)
    op2 = _pick(r0, 0)  # step 1
    return {"out0": _out(op2, [1, 256, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k, c = (params[key] for key in ('s0_n', 's0_k', 's1_channels'))

    def split(rows, bits, pieces):
        result = []
        for _ in range(pieces - 1):
            _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.ldexp(torch.ones_like(exponent, dtype=rows.dtype), exponent - bits)
            high = (rows / step).round() * step
            result.append(high)
            rows = rows - high
        return torch.stack((*result, rows), dim=-2)

    def pad(x, width):
        return torch.nn.functional.pad(x, (0, (-width) % 128))

    w = pad(module.op0_weight.reshape(n, k).T, n).reshape(k, -1, 128).transpose(0, 1)
    b = module.op0_bias if params['s0_bias'] else w.new_zeros(n)
    weights = torch.cat((split(pad(b.flatten(), n).reshape(-1, 128), 5, 3), w), dim=1)
    affine = torch.cat(tuple(split(pad(x.flatten(), c).reshape(-1, 128), 6, 3)
                             for x in (module.op2_weight * c**0.5, module.op2_bias)), dim=1)
    recip = split(torch.full((1, 128), 1 / c), 6, 2).reshape(2, 128)
    constants = torch.tensor([params['s1_eps'] * c, 1.5, -3.9375, -0.5,
                              -31 / 2048, 1 / 1024, 1 / 32])[:, None].expand(-1, 128)
    return {'w': weights.reshape(-1, 128), 'affine': affine.reshape(-1, 128),
            'controls': torch.cat((recip, constants))}
