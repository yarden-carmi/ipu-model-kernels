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
    """Arrange GEMM weights by output tile and split layer-norm constants."""
    n, k = int(params["s0_n"]), int(params["s0_k"])
    c = int(params["s1_channels"])
    weight = module.op0_weight.detach().reshape(n, k)
    w = torch.nn.functional.pad(weight, (0, 0, 0, (-n) % 128))
    w = w.reshape(-1, 128, k).transpose(1, 2).reshape(-1, 128)
    bias = module.op0_bias.detach().reshape(n) if params["s0_bias"] else weight.new_zeros(n)
    b = torch.nn.functional.pad(bias, (0, (-n) % 128)).reshape(-1, 128)
    def split(x, pieces=3, bits=6):
        x = x.reshape(-1, 128)
        parts = []
        for _ in range(pieces - 1):
            peak = x.abs().amax(dim=1, keepdim=True).clamp_min(1e-30)
            step = torch.exp2(torch.floor(torch.log2(peak)) - bits)
            hi = torch.round(x / step) * step
            parts.append(hi)
            x = x - hi
        return torch.stack((*parts, x), dim=1).reshape(-1, 128)

    def padded(x):
        return torch.nn.functional.pad(x.detach().reshape(-1), (0, (-c) % 128))

    scalars = torch.tensor([1 / c, params["s1_eps"] * c], dtype=torch.float32)[:, None].repeat(1, 128)
    controls = b.new_tensor([-3.96875, -7/1024, 1/512, 1/8])[:, None].expand(-1, 128)
    b = torch.cat((split(b, bits=3), controls))
    return {
        "w": w,
        "b": b,
        "gamma": split(padded(module.op2_weight) * (0.5 * c**0.5)),
        "beta": split(padded(module.op2_bias)),
        "scalars": torch.cat((split(scalars, 2), torch.tensor([[3.0], [0.5]]).repeat(1, 128))),
    }
