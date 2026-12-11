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
    r0 = aten.linear.default(_v(ins[0], [1, 64, 2048], [131072, 2048, 1], 0), module.op0_weight, module.op0_bias)
    op0 = _pick(r0, 0)  # step 0
    op0 = r_(op0, "s0")  # stored
    r0 = aten.add.Tensor(_v(ins[1], [1, 64, 512], [32768, 512, 1], 0), _v(op0, [1, 64, 512], [32768, 512, 1], 0))
    op1 = _pick(r0, 0)  # step 1
    op1 = r_(op1, "s1")  # stored
    r0 = aten.layer_norm.default(_v(op1, [1, 64, 512], [32768, 512, 1], 0), [512], module.op2_weight, module.op2_bias)
    op2 = _pick(r0, 0)  # step 2
    return {"out0": _out(op2, [1, 64, 512])}
# ---- end of the frozen reference ----


def fold(module, **params):
    k, n = params["s0_k"], params["s0_n"]
    pad = torch.nn.functional.pad
    nt = (n + 127) // 128

    def split(rows):
        _, exp = torch.frexp(rows.abs().amax(-1, keepdim=True))
        hi = torch.ldexp(torch.ldexp(rows, 5 - exp).round(), exp - 5)
        return torch.stack((hi, rows - hi), dim=-2)

    weight = pad(module.op0_weight.detach().reshape(n, k), (0, (-k) % 128, 0, (-n) % 128))
    weight = weight.reshape(nt, 128, -1).transpose(1, 2)
    bias = module.op0_bias.detach() if params["s0_bias"] else weight.new_zeros(n)
    bias = pad(bias.reshape(n), (0, (-n) % 128)).reshape(nt, 1, 128)
    w = torch.cat((bias, weight), dim=1).reshape(-1, 128)

    gamma = pad(module.op2_weight.detach().reshape(n), (0, (-n) % 128)).reshape(nt, 128)
    beta = pad(module.op2_bias.detach().reshape(n), (0, (-n) % 128)).reshape(nt, 128)
    avg = split(w.new_full((1, 128), 1.0 / n)).reshape(2, 128)
    eps = w.new_full((1, 128), params["s2_eps"])
    affine = torch.cat((split(gamma), split(beta)), dim=1).reshape(-1, 128)
    return {"w": w, "coeff": torch.cat((avg, eps, affine))}
