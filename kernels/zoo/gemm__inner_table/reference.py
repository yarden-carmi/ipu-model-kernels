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

    def digits(rows, count, bits):
        rows = rows.double().reshape(-1, 128)
        parts = []
        for _ in range(count - 1):
            _, exp = torch.frexp(rows.abs().amax(-1, keepdim=True))
            step = torch.ldexp(torch.ones_like(rows[:, :1]), exp - bits)
            hi = (rows / step).round() * step
            parts.append(hi)
            rows = rows - hi
        return torch.stack([*parts, rows], dim=1)

    w = module.op0_weight.reshape(n, k)
    b = module.op0_bias.reshape(n, 1) if params['s0_bias'] else w.new_zeros(n, 1)
    wb = torch.nn.functional.pad(torch.cat((b, w), 1), (0, 0, 0, (-n) % 128))
    wb = wb.reshape(-1, 128, k + 1).transpose(1, 2)
    gamma = torch.nn.functional.pad(module.op2_weight.flatten() * (0.5 * n**0.5), (0, (-n) % 128))
    beta = torch.nn.functional.pad(module.op2_bias.flatten(), (0, (-n) % 128))
    inv = digits(torch.full((1, 128), 1 / n, dtype=torch.float64), 2, 5).reshape(2, 128)
    return {
        'w': torch.nn.functional.pad(digits(wb, 2, 5).reshape(-1, 128), (0, 0, 0, 1)),
        'affine': torch.cat((digits(gamma, 2, 5), digits(beta, 2, 5)), dim=1).reshape(-1, 128),
        'scalars': torch.cat((torch.full((1, 128), -3.875), inv,
                              torch.tensor([[params['s1_eps'] * n], [3.0], [-7/512], [1/256]]).expand(-1, 128))),
    }
