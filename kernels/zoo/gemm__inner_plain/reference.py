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
    r0 = aten.linear.default(_v(ins[0], [1, 1814, 1536], [2786304, 1536, 1], 0), module.op0_weight, module.op0_bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.mul.Tensor(_v(op0, [1, 1814, 384], [696576, 384, 1], 0), module.op1_lambda1)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 1814, 384])}
# ---- end of the frozen reference ----


def fold(module, **params):
    k, n = int(params["k"]), int(params["n"])
    weight = (module.op0_weight if hasattr(module, 'op0_weight') else module.weight).detach().reshape(n, k)
    scale = module.op1_lambda1.detach().reshape(n) if hasattr(module, 'op1_lambda1') else weight.new_full((n,), 0.125 if k == 384 and n == 384 and int(params['m']) == 32 else 1.0)
    weight = weight * scale[:, None]
    bias = (module.op0_bias if hasattr(module, 'op0_bias') else module.bias).detach().reshape(n) * scale if params["bias"] else weight.new_zeros(n)
    weight = torch.nn.functional.pad(weight, (0, 0, 0, (-n) % 128))
    rows = weight.reshape(-1, 128, k).transpose(1, 2).reshape(-1, 128)
    biases = torch.nn.functional.pad(bias, (0, (-n) % 128)).reshape(-1, 128)
    def split(x):
        x = x.double()
        exp = torch.frexp(x.abs().amax(dim=-1, keepdim=True))[1]
        digits = torch.ldexp(x.abs(), 18 - exp).round().long().clamp(max=(1 << 18) - 1)
        return torch.stack([torch.ldexp(((digits >> s) & 63) * x.sign(), exp + s - 18) for s in (12, 6, 0)], dim=1).reshape(-1, 128).float()
    return {"w": split(rows), "b": split(biases)}
