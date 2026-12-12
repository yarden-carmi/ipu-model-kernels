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
    """Pack K panels and broadcast affine constants as residual sums."""
    def digits(x, mantissa=3, depth=14):
        parts = []
        for _ in range(3):
            scale = torch.floor(torch.log2(x.abs().amax(-1, keepdim=True).clamp_min(1e-38)))
            exponent = torch.maximum(torch.floor(torch.log2(x.abs())), scale - depth)
            step = torch.exp2(exponent - mantissa)
            hi = (x / step).round() * step
            hi = torch.minimum(hi.abs(), (2 - 2**-mantissa) * torch.exp2(scale)).copysign(hi)
            parts.append(hi)
            x = x - hi
        return torch.stack(parts, dim=-2)

    def broadcast(x):
        return x.reshape(-1, 1).expand(-1, 128)

    n, k, c = (params[key] for key in ("s0_n", "s0_k", "s1_channels"))
    w = module.op0_weight.double().reshape(n, k)
    w = torch.nn.functional.pad(w, (0, (-k) % 128)).reshape(n, -1, 128)
    b = module.op0_bias.double() if params["s0_bias"] else w.new_zeros(n)
    def pack(x):
        return digits(torch.nn.functional.pad(x, (0, (-n) % 128)).reshape(-1, 128))
    scalar = broadcast(w.new_tensor([-3.75, params["s1_eps"], 2.0]))
    reciprocal = digits(broadcast(w.new_tensor([1 / c]))).reshape(3, 128)
    gamma = pack(module.op2_weight.double())
    beta = pack(module.op2_bias.double())
    offsets = broadcast(torch.arange(32, dtype=w.dtype) / 1024 - 31 / 2048)
    factors = broadcast(w.new_tensor([1 / 32, 1 / 1024]))
    return {"w": digits(w, 4, 6)[:, :, :2].reshape(-1, 128),
            "aux": torch.cat((scalar, reciprocal, offsets, factors,
                              torch.cat((pack(b), gamma, beta), dim=1).reshape(-1, 128)))}
