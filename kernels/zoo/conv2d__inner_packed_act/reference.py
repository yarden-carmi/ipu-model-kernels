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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 112, 112], [802816, 12544, 112, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op0, [1, 64, 112, 112], [802816, 12544, 112, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 64, 112, 112])}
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

def _seed_fold(module, **params):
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
    if (False and params["h"] <= 32 and params["cin"] <= 64 and params["cout"] <= 128
            and params["groups"] == 1 and params["stride"] == 1
            and params["kh"] == params["kw"] == 3 and params["padding"] == 1):
        return _fast_weights(weight, bias)
    cout, cin, kh, kw = weight.shape
    groups = params["groups"]
    total_cin = params["cin"]
    dw = groups == total_cin == cout
    width = params["in0_d3"]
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
    if reuse and cin == cout == 128 and width <= 32 and 3 <= height <= 127:
        taps = padded.permute(2, 3, 0, 1).roll(-1, dims=2).reshape(-1, 128)
        result = torch.cat((result[:2], taps))
    elif reuse and cin >= 128:
        compact = 3 if width <= 64 else 1
        block_rows = 1 + kh * cin * kw
        pairs = result.view(blocks, block_rows, 2, 128)
        keep = torch.ones((block_rows, 2), dtype=torch.bool, device=rows.device)
        for tap in (range(1, 4) if compact == 3 else range(2, 2 + compact)):
            pairs[:, tap::3, 0] = rows.view(blocks, block_rows, 128)[:, tap::3]
            keep[tap::3, 1] = False
        result = pairs.flatten(1, 2)[:, keep.flatten()].reshape(-1, 128)
        if blocks == 1 and width <= 61 and 3 <= height <= 127:
            taps = result.new_zeros((3, (cin + 2) // 3 * 3, 3, 128))
            taps[:, :cin] = result[2:].reshape(3, cin, 3, 128)
            result = torch.cat((result[:2], taps.reshape(-1, 128)))
    return {'weights': torch.cat((result, result.new_zeros((1, 128))))}


def _parameters(module, **params):
    if hasattr(module, 'weight'):
        weight = module.weight
        bias = module.bias if params['bias'] else weight.new_zeros(weight.shape[0])
    else:
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double() * scale[:, None, None, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, 'op0_bias', None)
        if conv_bias is not None and params['bias']:
            bias = bias + conv_bias.double() * scale
    return weight.double(), bias.double()


def _outer_fold(module, **params):
    weight, bias = _parameters(module, **params)
    co, ci, kh, kw = weight.shape
    groups, total_ci = params['groups'], params['cin']
    if not (groups == total_ci == co <= 128 and (kh, kw, params['padding']) == (3, 3, 1)
            and min(params['out0_d2'], params['out0_d3']) >= 3):
        padded_ci = (total_ci + 127) // 128 * 128
        padded_co = (co + 127) // 128 * 128
        taps = weight.new_zeros((padded_co, kh, kw, padded_ci))
        per_group = co // groups
        for g in range(groups):
            out = slice(g * per_group, (g + 1) * per_group)
            taps[out, :, :, g * ci:(g + 1) * ci] = weight[out].permute(0, 2, 3, 1)
        b = weight.new_zeros((padded_co, 1, 128))
        b[:co, 0, 0] = bias
        rows = torch.cat((b, taps.reshape(padded_co, -1, 128)), dim=1)
        _, individual = torch.frexp(rows.abs())
        step = torch.exp2(individual.double() - 5)
        high = (rows / step).round() * step
        return {'weights': torch.stack((high, rows - high), dim=2).reshape(-1, 128)}
    rows = weight.new_zeros((10, 128))
    rows[0, :weight.shape[0]] = bias
    rows[1:, :weight.shape[0]] = weight[:, 0].flatten(1).T
    if params['cout'] <= 32:
        _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        _, individual = torch.frexp(rows.abs())
        step = torch.exp2(torch.maximum(individual - 6, exponent - 8).double())
        high = (rows / step).round() * step
        rows = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    return {'weights': rows}


def fold(module, **params):
    weight, bias = _parameters(module, **params)
    co, ci, kh, kw = weight.shape
    channels = params['cin']
    groups = params['groups']
    blocks = (channels + 127) // 128
    rows = weight.new_zeros((co, 1 + kh * kw * blocks, 128))
    taps = rows.new_zeros((co, kh, kw, blocks * 128))
    for g in range(groups):
        out = slice(g * (co // groups), (g + 1) * (co // groups))
        taps[out, :, :, g * ci:(g + 1) * ci] = weight[out].permute(0, 2, 3, 1)
    rows[:, 1:] = taps.reshape(co, -1, 128)
    rows[:, 0, 0] = bias
    if params['in0_d3'] == 112:
        _, exponent = torch.frexp(rows.abs())
        step = torch.exp2(exponent.double() - 4)
        high = (rows / step).round() * step
    else:
        _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exponent.double() - 6)
        high = (rows / step).round() * step
    digits = torch.stack((high, rows - high), dim=2).reshape(-1, 128)

    # Encode the bit masks as exact E2 values at a unit row scale.
    iw, ow = params['in0_d3'], params['out0_d3']
    chunks = (ow + 127) // 128
    masks = torch.zeros((chunks + 128, 128), dtype=torch.uint8)
    masks[:, 112:] = 255
    masks[:, -1] = 0
    for chunk in range(chunks):
        for tap in range(kw):
            for lane in range(min(128, ow - 128 * chunk)):
                if 0 <= 128 * chunk + lane + tap - params['padding'] < iw:
                    masks[chunk, tap * 16 + lane // 8] |= 1 << (lane % 8)
    for lane in range(128):
        masks[chunks + lane, lane // 8] = 1 << (lane % 8)
    exponent = ((masks >> 5) & 3).double()
    mantissa = (masks & 31).double()
    decoded = torch.where(exponent < 3, (1 + mantissa / 32) * torch.exp2(-exponent), mantissa / 128)
    return {'weights': digits, 'masks': torch.where(masks >= 128, -decoded, decoded)}
