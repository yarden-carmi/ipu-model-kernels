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
    r0 = aten.linear.default(_v(ins[0], [1, 257, 384], [98688, 384, 1], 0), module.op0_weight, module.op0_bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.mul.Tensor(_v(op0, [1, 257, 384], [98688, 384, 1], 0), module.op1_lambda1)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 257, 384])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params["n"]), int(params["k"])
    scale = module.op1_lambda1.detach().reshape(n)
    weight = module.op0_weight.detach().reshape(n, k) * scale[:, None]
    bias = module.op0_bias.detach().reshape(n) * scale if params["bias"] else weight.new_zeros(n)
    width = 2 * params["in0_d3"]
    if False:
        # Full tile streams output-channel vectors; tail channels use two packed dots.
        tail_bias = torch.nn.functional.pad(bias[128:], (0, 256 - n))
        dots = torch.nn.functional.pad(weight[128:].reshape(-1, width), (0, 128 - width))
        return {"w": torch.cat((bias[None, :128], weight[:128].T, tail_bias[None, :], dots))}
    padded = torch.nn.functional.pad(torch.cat((bias[:, None], weight), dim=1), (0, 0, 0, (-n) % 128))
    rows = padded.reshape(-1, 128, k + 1).permute(0, 2, 1).reshape(-1, 128)
    mx = torch.frexp(rows.abs().amax(-1, keepdim=True))[1]
    exp = torch.frexp(rows.abs())[1]
    grid = torch.ldexp(torch.ones_like(rows), torch.maximum(exp, mx - 2) - 6)
    high = rows.sign() * torch.minimum(torch.floor(rows.abs() / grid + 0.5) * grid, torch.ldexp(torch.full_like(mx, 63 / 64, dtype=rows.dtype), mx))
    low = rows - high
    both = torch.stack((high.reshape(-1, k + 1, 128), low.reshape(-1, k + 1, 128)), dim=1).reshape(-1, 128)
    return {"w": torch.cat((both, weight.new_zeros(1, 128)))}
