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
    n, k = params["s0_n"], params["s0_k"]
    weight = module.op0_weight.double().reshape(n, k)
    bias = module.op0_bias.double() if params["s0_bias"] else weight.new_zeros(n)

    def split(values, exponent_bits, count):
        parts = []
        mantissa = 7 - exponent_bits
        for _ in range(count - 1):
            _, exp = torch.frexp(values.abs())
            row_exp = exp.amax(-1, keepdim=True)
            grid_exp = torch.maximum(exp, row_exp - (2**exponent_bits - 2))
            step = torch.exp2((grid_exp - 1 - mantissa).double())
            bound = (2 - 2.0**-mantissa) * torch.exp2((row_exp - 1).double())
            hi = (values / step).round().mul(step).clamp(-bound, bound)
            parts.append(hi)
            values = values - hi
        return torch.stack([*parts, values], dim=-2)

    def padded(t):
        return torch.nn.functional.pad(t, (0, (-n) % 128)).reshape(-1, 128)

    w = torch.nn.functional.pad(weight, (0, 0, 0, (-n) % 128))
    w = w.reshape(-1, 128, k).transpose(1, 2)
    b = split(padded(bias), 3, 2)
    guard = torch.full_like(b[:, :1], -3.875)
    coeff = torch.cat((b, split(w, 3, 2).flatten(1, 2), guard), 1)
    affine = torch.cat((split(padded(module.op2_weight.double()), 2, 3),
                        split(padded(module.op2_bias.double()), 2, 3)), 1)
    inv = torch.full((1, 128), 1 / params["s1_channels"], dtype=torch.float64)
    scalars = torch.cat((split(inv, 2, 3).reshape(3, 128),
                         torch.tensor([params["s1_eps"], 1.5, -31/2048, 1/1024, 1/32, -3.875], dtype=torch.float64)
                         [:, None].expand(-1, 128)))
    return {"coeff": coeff.reshape(-1, 128), "affine": affine.reshape(-1, 128),
            "scalars": scalars}
