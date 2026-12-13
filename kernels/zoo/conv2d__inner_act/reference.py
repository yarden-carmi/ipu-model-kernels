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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 122, 162], [1264896, 19764, 162, 1], 0), module.op0_const0)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu.default(_v(op0, [1, 64, 120, 160], [1228800, 19200, 160, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 64, 120, 160])}
# ---- end of the frozen reference ----


def fold(module, **params):
    if hasattr(module, "op0_const0"):
        weight = module.op0_const0
        bias = getattr(module, "op0_const1", None) if params["bias"] else None
        if bias is None:
            bias = weight.new_zeros(weight.shape[0])
    elif hasattr(module, "weight"):
        weight = module.weight
        bias = module.bias if params["bias"] else weight.new_zeros(weight.shape[0])
    else:
        weight = module.op0_weight.double()
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, "op0_bias", None)
        if params["bias"] and conv_bias is not None:
            bias = bias + conv_bias.double() * scale
        weight = weight * scale[:, None, None, None]
    cout, ni, kh, kw = weight.shape
    groups = params['groups']
    cin = params['cin']
    pc = cout
    rows = weight.new_zeros((pc, 1 + kh * cin, kw), dtype=torch.double)
    rows[:cout, 0, 0] = bias
    taps = rows[:, 1:].view(pc, kh, cin, kw)
    outputs = cout // groups
    for group in range(groups):
        channels = slice(group * outputs, (group + 1) * outputs)
        taps[channels, :, group * ni:(group + 1) * ni, :] = weight[channels].permute(0, 2, 1, 3)

    kc = 127 // kw
    kgroups = (cin + kc - 1) // kc
    taps = torch.nn.functional.pad(rows[:, 1:].reshape(pc, kh, cin, kw), (0, 0, 0, kgroups * kc - cin))
    taps = taps.reshape(pc, kh * kgroups, kc * kw)
    rows = torch.nn.functional.pad(taps, (0, 128 - kc * kw))
    rows[:cout, 0, 127] = bias
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 5)
    high = (rows / step).round().clamp(-31, 31) * step
    digits = torch.stack((high, rows - high), dim=2)
    weights = digits.reshape(pc, -1, 128)

    ow, iw = params['out0_d3'], params['in0_d3']
    stride, pad = params['stride'], params['padding']
    outpack = 3 if params['out0_d2'] % 3 == 0 and ow % 16 == 0 and 64 < ow < 86 and not pad and stride == 1 and kw <= 3 else 1
    op = (outpack * ow + 127) // 128
    sw = 1 + (ow - 1) * stride
    sp = (sw + 127) // 128
    packed = False
    masks = torch.zeros((max(op + outpack - 1, sp + 1), 128), dtype=torch.uint8)

    def segment(idx, origin, width):
        for lane in range(128):
            pos = origin + lane
            if not 0 <= pos < width:
                continue
            for x in range(kw):
                if 0 <= pos + x - pad < iw:
                    masks[idx, 16 * x + lane // 8] |= 1 << (lane % 8)
            masks[idx, 112 + lane // 8] |= 1 << (lane % 8)

    if not packed and stride == 1 and (ow % 16 == 0 or ow <= 128) and ow <= 384 and kw <= 3:
        for r in range(op):
            for c in range(outpack):
                origin = r * 128 - c * ow
                if -128 < origin < ow:
                    segment(r + c, origin, ow)
    else:
        for b in range(sp):
            segment(b, b * 128 - 3 * packed, sw)
        masks[sp, :16] = 255

    exponent, mantissa = ((masks >> 5) & 3).double(), (masks & 31).double()
    decoded = torch.where(exponent < 3, (1 + mantissa / 32) * torch.exp2(-exponent), mantissa / 128)
    return {'weights': weights, 'masks': torch.where(masks >= 128, -decoded, decoded)}
