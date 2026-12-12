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
    weight = module.op0_weight.detach().float()
    n, k = weight.shape
    bias = module.op0_bias.detach().float() if params["s0_bias"] else weight.new_zeros(n)
    dots = weight.reshape(-1, 128, k).transpose(1, 2)
    rows = torch.cat((bias.reshape(-1, 1, 128), dots), dim=1).reshape(-1, 128)

    def split(x, pieces):
        x = x.detach().float().reshape(-1, 128)
        parts = []
        for _ in range(pieces - 1):
            peak = x.abs().amax(dim=1, keepdim=True).clamp_min(1e-30)
            step = torch.exp2(torch.floor(torch.log2(peak)) - 6)
            hi = torch.round(x / step) * step
            parts.append(hi)
            x = x - hi
        return torch.stack((*parts, x), dim=1).reshape(-1, 128)

    moments = torch.tensor([1 / n, 4 * params["s1_eps"] * n])[:, None].repeat(1, 128)
    return {
        "w": torch.nn.functional.pad(rows, (0, 0, 0, 1)),
        "guard": torch.tensor([-3.96875, -7 / 1024, 1 / 512, 1 / 8, -2, -1 / 1024, 1 / 512])[:, None].repeat(1, 128),
        "gamma": split(module.op2_weight * (0.5 * n**0.5), 3),
        "beta": split(module.op2_bias, 3),
        "scalars": torch.cat((split(moments, 2), torch.tensor([[3.0], [0.5]]).repeat(1, 128))),
    }
