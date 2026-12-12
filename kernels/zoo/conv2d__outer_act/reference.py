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
    import types
    ins = tuple(t.clone() for t in ins)  # an in-place operation below writes on its own copies
    module = types.SimpleNamespace(**{k: v.clone() if hasattr(v, 'clone') else v
                                      for k, v in vars(module).items()})
    r0 = aten.conv2d.default(_v(ins[0], [1, 3, 224, 224], [150528, 50176, 224, 1], 0), module.op0_weight, None, [2, 2], [3, 3])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 64, 112, 112], [802816, 12544, 112, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 64, 112, 112], [802816, 12544, 112, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 64, 112, 112])}
# ---- end of the frozen reference ----


def _fast_weights(weight, bias):
        co, ci, _, _ = weight.shape
        padded_bias = weight.new_zeros((1, 128))
        padded_bias[0, :co] = bias
        rows = [padded_bias]
        for y in (-1, 0, 1):
            for x in (-1, 0, 1):
                taps = [(dy + 1, dx + 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1)
                        if (not y or dy != y) and (not x or dx != x)]
                for i in range(0, len(taps), 2):
                    block = weight.new_zeros((co, 128))
                    for half, (dy, dx) in enumerate(taps[i:i + 2]):
                        block[:, 64 * half:64 * half + ci] = weight[:, :, dy, dx]
                    rows.append(block)
        rows.append(weight.new_zeros((1, 128)))
        return {"weights": torch.cat(rows)}

def fold(module, **params):
    if hasattr(module, "weight"):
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
    # The scanline variant walks columns, with image height on the lanes.
    weight = weight.transpose(-1, -2)
    co, group_ci, kh, kw = weight.shape
    stride, pad = params['stride'], params['padding']
    height, output_height = params['in0_d2'], params['out0_d2']
    lead = max(0, (kw - 1) // 2 - pad) if kw - 1 - pad > 3 else 0
    span = ((output_height - 1) * stride + lead + 128) // 128
    def mask_byte(bits):
        exponent, mantissa = (bits >> 5) & 3, bits & 31
        value = mantissa / 128 if exponent == 3 else (1 + mantissa / 32) / 2**exponent
        return -value if bits & 128 else value
    masks = weight.new_full((2*span + 1, 128), mask_byte(255))
    for j in range(span):
        for tap in (*range(kw), 7):
            for byte in range(16):
                bits = 0
                for bit in range(8):
                    lane = 128*j + 8*byte + bit - lead
                    if lane >= 0 and lane % stride == 0 and lane // stride < output_height:
                        if tap == 7 or 0 <= lane + tap - pad < height:
                            bits |= 1 << bit
                masks[j + (span if tap == 7 else 0), 16*tap + byte] = mask_byte(bits)
        masks[j, 112] = 1
        masks[j + span, 0] = 1
    masks[-1, 0] = 1
    packed = weight.new_zeros((co, group_ci, kh, 128))
    _, exp = torch.frexp(weight.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    high = (weight / step).round() * step
    packed[..., :16 * kw:16] = high
    residual = weight - high
    if params['stride'] == 2 and params['cin'] > params['groups']:
        _, exp = torch.frexp(residual.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 6)
        middle = (residual / step).round() * step
        low = torch.zeros_like(packed)
        low[..., :16 * kw:16] = middle
        extra = torch.zeros_like(packed)
        extra[..., :16 * kw:16] = residual - middle
        packed = torch.stack((packed, low, extra), dim=3)
    else:
        low = torch.zeros_like(packed)
        low[..., :16 * kw:16] = residual
        packed = torch.stack((packed, low), dim=3)
    b = weight.new_zeros((co, 2, 128))
    _, exp = torch.frexp(bias.abs())
    step = torch.exp2(exp.double() - 6)
    b[:, 0, 0] = (bias / step).round() * step
    b[:, 1, 0] = bias - b[:, 0, 0]
    return {'weights': torch.cat((b, packed.reshape(co, -1, 128)), dim=1).flatten(0, 1),
            'masks': masks}
    ci = params['cin']
    groups = params['groups']
    blocks = (ci + 127) // 128
    taps = weight.new_zeros((co, kh, kw, blocks * 128))
    for g in range(groups):
        outputs = slice(g * (co // groups), (g + 1) * (co // groups))
        taps[outputs, :, :, g * group_ci:(g + 1) * group_ci] = weight[outputs].permute(0, 2, 3, 1)
    b = weight.new_zeros((co, 2, 128))
    _, exponent = torch.frexp(bias.abs())
    step = torch.exp2(exponent.double() - 6)
    b[:, 0, 0] = (bias / step).round() * step
    b[:, 1, 0] = bias - b[:, 0, 0]
    taps = taps.reshape(co, -1, 128)
    if params['stride'] == 2:
        _, exponent = torch.frexp(taps.abs().amax(dim=-1, keepdim=True))
        _, element_exp = torch.frexp(taps.abs())
        step = torch.exp2(torch.maximum(element_exp, exponent - 1).double() - 5)
        high = (taps / step).round() * step
        taps = torch.stack((high, taps - high), dim=2).flatten(1, 2)
    return {'weights': torch.cat((b, taps), dim=1).flatten(0, 1)}
    if (False and params["h"] <= 32 and params["cin"] <= 64 and params["cout"] <= 128
            and params["groups"] == 1 and params["stride"] == 1
            and params["kh"] == params["kw"] == 3 and params["padding"] == 1):
        return _fast_weights(weight, bias)
    cout, cin, kh, kw = weight.shape
    groups = params["groups"]
    total_cin = params["cin"]
    dw = groups == total_cin == cout
    width = params["in0_d3"]
    if (False and groups == 1 and cin <= 64 and cin % 4 == 0 and cout <= 64 and width <= 61
            and params['in0_d2'] <= 127 and kh == kw == 3
            and params['padding'] == params['stride'] == 1):
        b = weight.new_zeros((2, 128))
        _, exp = torch.frexp(bias.abs().max())
        step = torch.exp2(exp.double() - 6)
        b[0, :cout] = (bias / step).round() * step
        b[1, :cout] = bias - b[0, :cout]
        taps = weight.new_zeros((5, cout, 128))
        for i, pair in enumerate((((0, 0), (0, 1)), ((1, 0), (1, 1)),
                                  ((2, 0), (2, 1)), ((0, 2), (1, 2)), ((2, 2),))):
            for half, (y, x) in enumerate(pair):
                taps[i, :, half * 64:half * 64 + cin] = weight[:, :, y, x]
        return {'weights': torch.cat((b, taps.flatten(0, 1), b.new_zeros((1, 128))))}
    if (width > 128 and width % 8 == 0 and width == 2 * params["out0_d3"]
            and params["stride"] == 2 and groups == 1 and cin <= 3 and cout <= 32 and kw >= 2):
        taps = sorted(range(kw), key=lambda k: ((k - params["padding"]) % 2, k))
        rows = torch.cat((bias.reshape(1, cout), weight[:, :, :, taps].permute(2, 1, 3, 0).reshape(-1, cout)))
        _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exponent.double() - 6)
        high = (rows / step).round().clamp(-63, 63) * step
        digits = torch.stack((high, rows - high), dim=1).reshape(-1, cout)
        padded = weight.new_zeros((digits.shape[0] + 1, 128))
        for slot in range(4):
            padded[:-1, slot * 32:slot * 32 + cout] = digits
        return {"weights": padded}
    if cout <= 32 and kw - params["padding"] <= 4 and dw:
        packed = weight.new_zeros((cout, cin, 128))
        packed[:, 0, 0] = bias
        packed[:, :, 1:1 + kh * kw] = weight.flatten(2)
        _, exponent = torch.frexp(packed.abs().amax(dim=-1, keepdim=True))
        _, individual = torch.frexp(packed.abs())
        # Round each coefficient on its own mantissa grid, bounded by the row's
        # smallest normal exponent, and give the residual its own row scale.
        step = torch.exp2(torch.maximum(individual, exponent - 6).double() - 5)
        high = (packed / step).round() * step
        rows = torch.stack((high, packed - high), dim=2).reshape(-1, 128)
        return {"weights": torch.cat((rows, rows.new_zeros((1, 128))))}
    if groups != 1:
        expanded = weight.new_zeros((cout, total_cin, kh, kw))
        outputs = cout // groups
        for group in range(groups):
            expanded[group * outputs:(group + 1) * outputs, group * cin:(group + 1) * cin] = weight[group * outputs:(group + 1) * outputs]
        weight = expanded
        cin = total_cin
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks * 128, cin, kh, kw))
    padded[:cout] = weight
    b = weight.new_zeros(blocks * 128)
    b[:cout] = bias
    rows = []
    width = params.get("in0_d3", params["w"])
    height = params.get("in0_d2", params["h"])
    reuse = width <= 128 and params["stride"] == params["padding"] == 1 and kh == kw == 3
    for block in range(blocks):
        rows.append(b[block * 128:(block + 1) * 128].reshape(1, 128))
        order = (2, 1, 3, 0) if reuse else (2, 3, 1, 0)
        rows.append(padded[block * 128:(block + 1) * 128].permute(*order).reshape(-1, 128))
    rows = torch.cat(rows)
    def digit(values):
        _, exp = torch.frexp(values.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 6)
        return (values / step).round().clamp(-63, 63) * step
    high = digit(rows)
    result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    if params['stride'] == 2 and cin >= 16:
        whole = rows.reshape(blocks, 1 + kh * kw * cin, 128)
        bias_pair = result.reshape(blocks, -1, 128)[:, :2]
        result = torch.cat((bias_pair, whole[:, 1:]), dim=1).reshape(-1, 128)
    if reuse and cin == cout == 128 and width <= 32 and 3 <= height <= 127:
        taps = padded.permute(2, 3, 0, 1).roll(-1, dims=2).reshape(-1, 128)
        result = torch.cat((result[:2], taps))
    elif reuse and cin >= 64:
        compact = 3 if width <= 64 else 1
        block_rows = 1 + kh * cin * kw
        pairs = result.view(blocks, block_rows, 2, 128)
        keep = torch.ones((block_rows, 2), dtype=torch.bool, device=rows.device)
        for tap in (range(1, 4) if compact == 3 else range(2, 2 + compact)):
            pairs[:, tap::3, 0] = rows.view(blocks, block_rows, 128)[:, tap::3]
            keep[tap::3, 1] = False
        result = pairs.flatten(1, 2)[:, keep.flatten()].reshape(-1, 128)
        if cin >= 128 and blocks == 1 and width <= 61 and 3 <= height <= 127:
            taps = result.new_zeros((3, (cin + 2) // 3 * 3, 3, 128))
            taps[:, :cin] = result[2:].reshape(3, cin, 3, 128)
            result = torch.cat((result[:2], taps.reshape(-1, 128)))
    return {'weights': torch.cat((result, result.new_zeros((1, 128))))}
