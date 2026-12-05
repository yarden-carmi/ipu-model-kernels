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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 64, 64], [262144, 4096, 64, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 64, 64, 64])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Fuse inference batch norm and panelize each filter in channel/tap order."""
    weight = getattr(module, "op0_weight", getattr(module, "weight", None)).double()
    bias = getattr(module, "op0_bias", getattr(module, "bias", None))
    bias = bias.double() if params["bias"] and bias is not None else weight.new_zeros(weight.shape[0])
    if hasattr(module, "op1_running_var"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    if params["in0_d3"] >= 64:
        taps = weight[:, :, [0, 2, 1], :].reshape(weight.shape[0], -1)
        parts = [torch.nn.functional.pad(p, (0, 128 - p.shape[1]))
                 for p in taps.split(126, dim=1)]
        parts[0][:, 127] = bias
        packed = torch.stack(parts, dim=1).reshape(-1, 128)
        packed = torch.cat((packed, weight.new_zeros((1, 128))))
        return {"weights": packed, "masks": weight.new_zeros((20, 128))}
    taps = weight.flatten(1)
    panels = torch.nn.functional.pad(taps, (0, (-taps.shape[1]) % 128)).reshape(weight.shape[0], -1, 128)
    _, exponent = torch.frexp(panels.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent.double() - 6)
    high = (panels / step).round().clamp(-63, 63) * step
    digits = torch.stack((high, panels - high), dim=2).flatten(1, 2)
    width = params["out0_d3"]
    bias_row = weight.new_zeros((weight.shape[0], 1, 128))
    bias_row[:, :, :2 * width] = bias[:, None, None]
    if width <= 16 and width % 8 == 0:
        bias_row[:, :, 32:32 + 2 * width] = bias[:, None, None]
    rows = torch.cat((bias_row, digits), dim=1)
    x = torch.arange(width, device=weight.device)
    masks = weight.new_zeros((20, 128))
    for kx in range(3):
        valid = (x + kx - 1 >= 0) & (x + kx - 1 < params["in0_d3"])
        masks[1 + kx, :2 * width] = valid.repeat(2)
        masks[4 + kx, :width] = valid
        masks[7 + kx, width:2 * width] = valid
    if width <= 16 and width % 8 == 0:
        masks[10:, 96:96 + 2 * width] = masks[:10, :2 * width]
    return {"weights": rows.reshape(-1, 128), "masks": masks}
