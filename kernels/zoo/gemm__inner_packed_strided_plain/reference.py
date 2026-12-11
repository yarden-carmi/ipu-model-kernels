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
    op0 = r_(op0, "s0")  # stored
    r0 = aten.add.Tensor(_v(op0, [1, 256, 768], [196608, 768, 1], 0), _v(ins[1], [1, 256, 768], [196608, 768, 1], 0))
    op1 = _pick(r0, 0)  # step 1
    op1 = r_(op1, "s1")  # stored
    r0 = aten.layer_norm.default(_v(op1, [1, 256, 768], [196608, 768, 1], 0), [768], module.op2_weight, module.op2_bias, 1e-12)
    op2 = _pick(r0, 0)  # step 2
    return {"out0": _out(op2, [1, 256, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Tile weights on the output axis and split weights and affine constants for precision."""
    n, k = params["s0_n"], params["s0_k"]
    w = module.op0_weight.detach().reshape(n, k)
    b = module.op0_bias.detach().reshape(n) if params["s0_bias"] else w.new_zeros(n)
    rows = torch.cat((b[:, None], w), dim=1).reshape(-1, 128, k + 1).transpose(1, 2)

    def digits(rows):
        exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
        value = torch.ldexp(rows.abs(), 15 - exp).round().long().clamp(max=32767)
        return torch.stack([
            torch.ldexp(((value >> shift) & 31) * rows.sign(), exp + shift - 15)
            for shift in (10, 5, 0)
        ], dim=-2).reshape(-1, 128)

    affine = torch.stack((module.op2_weight.detach().reshape(-1, 128),
                          module.op2_bias.detach().reshape(-1, 128)), dim=1)
    aux = w.new_tensor([1 / n, params["s2_eps"], 1.5, 0.5, 0.0])
    # A single scalar per row uses its own scale, but split 1/N separately below.
    aux = aux[:, None].expand(-1, 128).clone()
    step = 2.0 ** (int(torch.frexp(aux[0, 0])[1]) - 6)
    hi = round(float(aux[0, 0]) / step) * step
    aux[4] = aux[0] - hi
    aux[0] = hi
    peak = rows.abs().amax(dim=-1, keepdim=True)
    step = torch.ldexp(torch.ones_like(peak), torch.frexp(peak)[1] - 5)
    hi = torch.round(rows / step) * step
    weights = torch.stack((hi, rows - hi), dim=-2).reshape(-1, 128)
    return {"w": torch.nn.functional.pad(weights, (0, 0, 0, 1)),
            "aff": torch.cat((aux, digits(affine)))}
