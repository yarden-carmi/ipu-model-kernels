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
    r0 = aten.conv2d.default(_v(ins[0], [1, 3, 480, 640], [921600, 307200, 640, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 32, 480, 640], [9830400, 307200, 640, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 0.001, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 32, 480, 640])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.op0_weight.detach().double()
    scale = module.op1_weight.double() / torch.sqrt(module.op1_running_var.double() + 0.001)
    weight = weight * scale[:, None, None, None]
    cout = weight.shape[0]
    # Match the patch stream's vertical tap, input channel, horizontal tap order.
    taps = weight.permute(0, 2, 1, 3).reshape(cout, -1)
    panels = torch.nn.functional.pad(taps, (0, (-taps.shape[1]) % 128))
    bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    raw = torch.cat((bias[:, None, None].expand(-1, 1, 128), panels.reshape(cout, -1, 128)), dim=1)
    _, exponent = torch.frexp(raw.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent.double() - 5)
    high = (raw / step).round().clamp(-31, 31) * step
    rows = torch.stack((high, raw - high), dim=2)

    ow = min(params["out0_d3"], 128)
    x = torch.arange(ow, device=weight.device) * params["stride"]
    masks = weight.new_zeros((4, 128))
    for kx in range(3):
        ix = x + kx - params["padding"]
        masks[kx + 1, :ow] = (ix >= 0) & (ix < params["in0_d3"])
    return {"weights": rows.reshape(-1, 128), "masks": masks}
