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
    groups = (n + 127) // 128

    def split(x, bits, count):
        parts = []
        for _ in range(count - 1):
            _, exponent = torch.frexp(x.abs().amax(dim=-1, keepdim=True))
            step = torch.ldexp(torch.ones_like(x[..., :1]), exponent - bits)
            hi = (x / step).round() * step
            parts.append(hi)
            x = x - hi
        return torch.stack((*parts, x), dim=-2)

    def pad(x):
        return torch.nn.functional.pad(x.double(), (0, (-n) % 128))

    weights = pad(module.op0_weight.double().reshape(n, k).T)
    weights = weights.reshape(k, groups, 128).transpose(0, 1)
    bias = pad(module.op0_bias if params['s0_bias'] else torch.zeros(n)).reshape(groups, 128)
    guard = torch.full_like(bias[:, None], -3.9375)
    w = torch.cat((split(bias, 5, 2), split(weights, 5, 2).reshape(groups, 2*k, 128), guard), dim=1)
    gamma = pad(module.op2_weight).reshape(groups, 128) * n**0.5
    beta = pad(module.op2_bias).reshape(groups, 128)
    scalars = torch.tensor([1/n, n * params['s1_eps'], 0.5, 1.5], dtype=torch.double)
    return {'w': w.reshape(-1, 128), 'norm': torch.cat((
        scalars[:, None].expand(-1, 128), torch.cat((split(gamma, 7, 2), split(beta, 7, 2)), dim=1).reshape(-1, 128),
        torch.tensor([1/32, -31/2048, 2/2048], dtype=torch.double).repeat(43)[:128][None]
    ))}
