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
    r0 = aten.linear.default(_v(ins[0], [1, 256, 3072], [786432, 3072, 1], 0), module.op0_weight, module.op0_bias)
    op0 = _pick(r0, 0)  # step 0
    op0 = r_(op0, "s0")  # stored
    r0 = aten.add.Tensor(_v(op0, [1, 256, 768], [196608, 768, 1], 0), _v(ins[1], [1, 256, 768], [196608, 768, 1], 0))
    op1 = _pick(r0, 0)  # step 1
    op1 = r_(op1, "s1")  # stored
    r0 = aten.layer_norm.default(_v(op1, [1, 256, 768], [196608, 768, 1], 0), [768], module.op2_weight, module.op2_bias, 1e-12)
    op2 = _pick(r0, 0)  # step 2
    return {"out0": _out(op2, [1, 256, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    w = module.op0_weight
    n, k = w.shape
    t = n // 128
    w = w.reshape(t, 128, k).transpose(1, 2).contiguous().reshape(-1, 128)

    def pieces(x):
        x = x.reshape(t, 128)
        scale = x.abs().amax(dim=1, keepdim=True).clamp_min(2.0**-126)
        unit = torch.exp2(torch.floor(torch.log2(scale)) - 10)
        step = torch.maximum(unit, torch.exp2(torch.floor(torch.log2(x.abs())) - 4))
        hi = torch.round(x / step) * step
        return torch.stack((hi, x - hi), dim=1).reshape(-1, 128)

    bias = getattr(module, 'op0_bias', None)
    if bias is None:
        bias = torch.zeros_like(module.op2_bias)
    # Two terms of 1/n and one independent epsilon row.
    inv = 1.0 / n
    hi = round(inv * 2**(n.bit_length() + 4)) * 2.0**(-n.bit_length() - 4)
    scalar = w.new_tensor([hi, inv - hi, params['s2_eps'], 0.5])[:, None].expand(-1, 128)
    affine = torch.cat((pieces(bias), pieces(module.op2_weight), pieces(module.op2_bias), scalar))
    return {'w': w, 'affine': affine}
