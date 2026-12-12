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
    n, k = params['s0_n'], params['s0_k']
    weight = module.op0_weight.detach().reshape(n, k)
    bias = module.op0_bias.detach() if params['s0_bias'] else weight.new_zeros(n)

    def split(rows, bits):
        rows = rows.double()
        digits = []
        for _ in range(3):
            _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.ldexp(torch.ones_like(rows[..., :1]), exponent - bits)
            limit = (1 << bits) - 1
            digit = (rows / step).round().clamp(-limit, limit) * step
            digits.append(digit)
            rows = rows - digit
        return torch.stack(digits, dim=-2).reshape(-1, 128).float()

    matrix = torch.cat((bias.reshape(1, n), weight.T)).reshape(k + 1, -1, 128)
    gamma = module.op2_weight.detach().reshape(-1, 128)
    beta = module.op2_bias.detach().reshape(-1, 128)
    # Scale gamma to use rsqrt of the sum rather than of the average.
    affine = torch.stack((gamma * n**0.5, beta), dim=1)
    recip = 1.0 / n
    scale = 1 << (n.bit_length() - 1)
    recip_hi = round(recip * scale * 64) / (scale * 64)
    controls = [-5.5, -63 / 2048, 1 / 1024, 0.5, recip_hi, recip - recip_hi,
                n * params['s1_eps'], 1, 1.5]
    return {'matrix': split(matrix.transpose(0, 1), 5),
            'affine': split(affine, 6),
            'controls': torch.tensor(controls)[:, None].repeat(1, 128)}
