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
    cout, cin, kh, kw = weight.shape
    groups = params["groups"]
    total_cin = params["cin"]
    def digit(values):
        _, exp = torch.frexp(values.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 6)
        return (values / step).round().clamp(-63, 63) * step

    if groups != 1 and not (groups == total_cin == cout):
        expanded = weight.new_zeros((cout, total_cin, kh, kw))
        outputs = cout // groups
        for group in range(groups):
            expanded[group * outputs:(group + 1) * outputs, group * cin:(group + 1) * cin] = weight[group * outputs:(group + 1) * outputs]
        weight = expanded
        cin = total_cin
    rows = weight.new_zeros((cout, 1 + kh * cin, kw))
    rows[:, 0, 0] = bias
    rows[:, 1:] = weight.permute(0, 2, 1, 3).reshape(cout, kh * cin, kw)
    high = digit(rows)
    digits = torch.stack((high, rows - high), dim=-2)
    width = params['out0_d3']
    if (kw == 3 and params['stride'] == 1 and width <= params['in0_d3']
            and ((params['padding'] == 1 and width > 128)
                 or (params['padding'] == 0 and width > 64))):
        # The wide pipeline stores the center coefficient directly in the
        # leading row; the two shifted taps retain their residual digits.
        digits[:, 1:, 0, 1] = rows[:, 1:, 1]
        digits[:, 1:, 1, 1] = 0
    masks = torch.zeros((131, 128), dtype=torch.uint8)
    masks[:, 112:] = 255
    masks[129] = 255
    for lane in range(128):
        masks[lane, lane // 8] = 1 << (lane % 8)
    tail = (params['in0_d3'] - 1) % 128 + 1
    for x in range(kw):
        start = max(0, params['padding'] - x) if params['in0_d3'] <= 128 else 0
        for lane in range(start, min(128, tail + params['padding'] - x)):
            masks[128, x * 16 + lane // 8] |= 1 << (lane % 8)
    masks[:130, -1] = 0
    exponent, mantissa = ((masks >> 5) & 3).double(), (masks & 31).double()
    decoded = torch.where(exponent < 3, (1 + mantissa / 32) * torch.exp2(-exponent), mantissa / 128)
    decoded = torch.where(masks >= 128, -decoded, decoded)
    packed = torch.nn.functional.pad(digits, (0, 128 - kw)).reshape(-1, 128)
    return {'weights': torch.cat((packed, packed.new_zeros((1, 128)))), 'masks': decoded}
