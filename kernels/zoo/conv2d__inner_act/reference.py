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
    r0 = aten.conv2d.default(_v(ins[0], [1, 32, 518, 686], [11371136, 355348, 686, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu.default(_v(op0, [1, 32, 518, 686], [11371136, 355348, 686, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 32, 518, 686])}
# ---- end of the frozen reference ----


def fold(module, **params):
    if hasattr(module, 'weight'):
        weight = module.weight
        bias = module.bias if params['bias'] else weight.new_zeros(weight.shape[0])
    else:
        weight = module.op0_weight.double()
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, 'op0_bias', None)
        if params['bias'] and conv_bias is not None:
            bias = bias + conv_bias.double() * scale
        weight = weight * scale[:, None, None, None]

    co, ci, kh, kw = weight.shape
    vector = kw - params['padding'] <= 4 and (params['stride'] == 1 or params['out0_d3'] <= 64)
    taps = weight.transpose(1, 2)

    def digit(values):
        _, exponent = torch.frexp(values.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exponent.double() - 6)
        return (values / step).round() * step

    digits = 3 if vector and params['stride'] == 2 else 2
    packed = weight.new_zeros((co, kh, ci, digits, 128))
    spacing = 1 if vector else 16
    high = digit(taps)
    packed[..., 0, :kw * spacing:spacing] = high
    residual = taps - high
    if digits == 3:
        middle = digit(residual)
        packed[..., 1, :kw] = middle
        packed[..., 2, :kw] = residual - middle
    else:
        packed[..., 1, :kw * spacing:spacing] = residual

    b = weight.new_zeros((co, 2, 128))
    high_bias = digit(bias[:, None]).squeeze(-1)
    b[:, 0, 0] = high_bias
    b[:, 1, 0] = bias - high_bias
    rows = torch.cat((b, packed.reshape(co, -1, 128)), dim=1).flatten(0, 1)
    masks = weight.new_full((1, 128), -31 / 128)
    masks[:, :16] = (1 + 21 / 32) / 4  # 0x55 in e2
    masks[:, 16:32] = -(1 + 10 / 32) / 2  # 0xaa in e2
    masks[:, 96] = 1  # Anchor the scale in an unused slot.
    return {'weights': torch.cat((rows.new_zeros((1, 128)), rows)), 'masks': masks}
