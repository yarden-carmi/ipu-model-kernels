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
    r0 = aten.linear.default(_v(ins[0], [1, 1829, 384], [702336, 384, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    op0 = r_(op0, "s0")  # stored
    r0 = aten.add.Tensor(_v(op0, [1, 1829, 384], [702336, 384, 1], 0), _v(ins[1], [1, 1829, 384], [702336, 384, 1], 0))
    op1 = _pick(r0, 0)  # step 1
    return {"out0": _out(op1, [1, 1829, 384])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Tile output channels and split coefficients into two precision planes."""
    n, k = params["s0_n"], params["s0_k"]
    weight = module.weight.double().reshape(n, k)
    coeff = weight.new_zeros((n // 128, k + 1, 128))
    if params["s0_bias"] and getattr(module, "bias", None) is not None:
        coeff[:, 0, :] = module.bias.double().reshape(-1, 128)
    coeff[:, 1:, :] = weight.reshape(-1, 128, k).transpose(1, 2)
    coeff = coeff.reshape(-1, 128)
    exponent = torch.frexp(coeff.abs().amax(dim=1, keepdim=True))[1]
    quantum = torch.ldexp(torch.ones_like(coeff[:, :1]), exponent - 5)
    hi = torch.round(coeff / quantum) * quantum
    stream = coeff.new_zeros((2 * coeff.shape[0] + 1, 128))
    stream[:-1:2] = hi
    stream[1::2] = coeff - hi
    assert torch.isfinite(stream).all(), "non-finite folded batch normalization coefficients"
    return {"w": stream}
