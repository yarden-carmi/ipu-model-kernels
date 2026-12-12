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
    r0 = aten.linear.default(_v(ins[0], [1, 1829, 1536], [2809344, 1536, 1], 0), module.op0_weight, module.op0_bias)
    op0 = _pick(r0, 0)  # step 0
    op0 = r_(op0, "s0")  # stored
    r0 = aten.add.Tensor(_v(op0, [1, 1829, 384], [702336, 384, 1], 0), _v(ins[1], [1, 1829, 384], [702336, 384, 1], 0))
    op1 = _pick(r0, 0)  # step 1
    op1 = r_(op1, "s1")  # stored
    r0 = aten.layer_norm.default(_v(op1, [1, 1829, 384], [702336, 384, 1], 0), [384], module.op2_weight, module.op2_bias, 1e-12)
    op2 = _pick(r0, 0)  # step 2
    return {"out0": _out(op2, [1, 1829, 384])}
# ---- end of the frozen reference ----


def fold(module, **params):
    def pieces(x):
        result = []
        for _ in range(2):
            peak = x.abs().amax(dim=-1, keepdim=True)
            _, exp = torch.frexp(peak)
            unit = torch.ldexp(torch.ones_like(peak), exp - 7)
            hi = (x.abs() / unit + 0.5).floor().clamp(max=127) * unit * x.sign()
            result.append(hi)
            x = x - hi
        return torch.stack([*result, x], dim=-2)

    channels = int(params['s2_channels'])
    k = int(params['s0_k'])
    w = torch.nn.functional.pad(module.op0_weight, (0, (-k) % 128)).reshape(-1, (k + 127) // 128, 128)
    w = torch.cat([chunk.transpose(0, 1).reshape(-1, 128) for chunk in w.split(128)])
    bias = module.op0_bias if params['s0_bias'] else torch.zeros_like(module.op2_bias)
    affine = torch.stack((bias, module.op2_weight, module.op2_bias))
    affine = torch.nn.functional.pad(affine, (0, (-channels) % 128))
    # Scalar factors occupy whole constant rows to preserve their own scale.
    scalar = torch.zeros((8, 128), dtype=w.dtype, device=w.device)
    scalar[:3] = pieces(scalar.new_full((1, 128), 1.0 / channels))[0]
    scalar[3] = float(params['s2_eps'])
    scalar[4] = 1.0
    scalar[5] = 0.5
    return {
        'weight': w,
        'coeff': torch.cat((scalar, pieces(affine.reshape(3, -1, 128).transpose(0, 1)).reshape(-1, 128))),
    }
