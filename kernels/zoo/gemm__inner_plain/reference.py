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
    """Pack bias and weights in output-channel tiles."""
    k, n = int(params["k"]), int(params["n"])
    raw = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach()
    weight = raw.T.contiguous() if k != n and tuple(raw.shape) == (k, n) else raw.reshape(n, k)
    bias = getattr(module, 'op0_bias', getattr(module, 'bias', None)).detach().reshape(n) if params["bias"] else weight.new_zeros(n)
    if hasattr(module, 'op1_lambda1'):
        scale = module.op1_lambda1.detach().reshape(n)
        weight = weight * scale[:, None]
        bias = bias * scale
    weight = torch.nn.functional.pad(weight, (0, (-k) % 128)).reshape(n, -1, 128)
    def split(x):
        if not hasattr(module, 'op1_lambda1'):
            return (x, torch.zeros_like(x), torch.zeros_like(x))
        parts = []
        for _ in range(2):
            a = x.abs()
            scale = torch.floor(torch.log2(a.amax(dim=-1, keepdim=True).clamp_min(2.0**-126)))
            exponent = torch.floor(torch.log2(a.clamp_min(2.0**-126)))
            step = torch.pow(2.0, torch.maximum(exponent, scale - 2) - 5)
            rounded = torch.floor(a / step + 0.5) * step
            hi = x.sign() * torch.minimum(rounded, torch.pow(2.0, scale) * (2.0 - 2.0**-5))
            parts.append(hi)
            x = x - hi
        return (*parts, x)
    parts = torch.stack(split(weight), dim=2).reshape(n, -1, 128)
    b = torch.stack(split(bias[:, None].expand(-1, 128)), dim=1)
    return {"w": torch.cat((b, parts), dim=1).reshape(-1, 128).contiguous()}
