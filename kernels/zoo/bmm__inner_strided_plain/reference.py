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
    r0 = aten.matmul.default(_v(ins[0], [1, 12, 128, 64], [294912, 64, 2304, 1], 0), _v(ins[0], [1, 12, 64, 128], [294912, 64, 1, 2304], 768))
    op0 = _pick(r0, 0)  # step 0
    op0 = r_(op0, "s0")  # stored
    r0 = aten.mul.Tensor(_v(op0, [1, 12, 128, 128], [196608, 16384, 128, 1], 0), 0.125)
    op1 = _pick(r0, 0)  # step 1
    op1 = r_(op1, "s1")  # stored
    r0 = aten.add.Tensor(_v(op1, [1, 12, 128, 128], [196608, 16384, 128, 1], 0), module.op2_const0)
    op2 = _pick(r0, 0)  # step 2
    op2 = r_(op2, "s2")  # stored
    r0 = aten.softmax.int(_v(op2, [1, 12, 128, 128], [196608, 16384, 128, 1], 0), -1)
    op3 = _pick(r0, 0)  # step 3
    return {"out0": _out(op3, [1, 12, 128, 128])}
# ---- end of the frozen reference ----


def fold(module, **params):
    # Keep the dot product unscaled in the accumulator; express bias in
    # the same units and defer the common factor to the exp2 conversion.
    n = params["s0_n"]
    bias = torch.nn.functional.pad(
        module.op2_const0.reshape(-1, n).float() * 8.0, (0, 128 - n)
    )
    planes = []
    residual = bias
    for _ in range(3):
        _, exp = torch.frexp(residual.abs().amax(dim=-1, keepdim=True))
        step = torch.ldexp(torch.ones_like(exp, dtype=torch.float32), (exp - 7).clamp(-149, 120))
        bins = torch.floor(residual.abs() / step + 0.5).clamp(max=127)
        planes.append((bins * step).copysign(residual))
        residual = residual - planes[-1]
    bounds = bias.new_tensor([-128.0, 0.25])[:, None].expand(2, 128)
    masks = bias.new_full((1, 128), -63.0 / 64.0)
    masks[:, 24:32] = 1.0
    masks[:, 32:40] = 1.0
    return {"bias": torch.cat([bounds, masks, torch.stack(planes, dim=1).reshape(-1, 128)])}
