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
    """Fold the output scale into linear parameters, then split into radix-32 planes."""
    k, n = int(params["k"]), int(params["n"])
    d3 = int(params["in0_d3"])
    weight = getattr(module, "op0_weight", getattr(module, "weight", None)).detach().reshape(n, k).double()
    scale = getattr(module, "op1_lambda1", weight.new_ones(n)).detach().reshape(n).double()
    zero_scale = scale == 0
    # Preserve the linear result's sign for an exactly zero post-scale.
    scale = torch.where(zero_scale, torch.copysign(torch.ones_like(scale), scale), scale)
    weight = weight * scale[:, None]
    bias = (getattr(module, "op0_bias", getattr(module, "bias", None)).detach().reshape(n).double() * scale
            if params["bias"] else weight.new_zeros(n))
    phases = d3 if k % d3 else 1
    chunks = (k + phases - 1 + d3 - 1) // d3
    rows = weight.new_zeros(n, phases, chunks + 1, 128)
    if phases == 1:
        rows[:, 0, 0, :] = bias[:, None]
    else:
        rows[:, :, 0, 0] = bias[:, None]
    for phase in range(phases):
        shifted = torch.nn.functional.pad(weight, (phase, chunks * d3 - k - phase))
        rows[:, phase, 1:, :d3] = shifted.reshape(n, chunks, d3)
    exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
    digits = torch.ldexp(rows.abs(), 20 - exp).round().long().clamp(max=1048575)
    planes = [torch.ldexp(((digits >> shift) & 31) * rows.sign(), exp + shift - 20)
              for shift in (15, 10, 5, 0)]
    packed = torch.stack(planes, dim=-2)
    # Exact cancellation seeds a zero bias without all-zero NX8 rows.
    if phases == 1:
        packed[bias == 0, 0, 0] = weight.new_tensor([1, -1, 1, -1])[:, None]
    else:
        packed[bias == 0, :, 0, :, 0] = weight.new_tensor([1, -1, 1, -1])
    if d3 < 128:
        # A completely zero NX8 row decodes to epsilon, not zero. Give
        # zero weight planes metadata using a lane outside the reduction.
        dots = packed[:, :, 1:]
        dots[..., d3] = (dots == 0).all(dim=-1)
    gate = weight.new_ones(n, 1, 128)
    gate[zero_scale, 0, 0] = 0
    return {"w": torch.cat((gate, packed.reshape(n, -1, 128)), dim=1).reshape(-1, 128).float()}
