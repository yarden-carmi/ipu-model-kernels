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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op0_weight, None, [2, 2], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 128, 28, 28], [100352, 784, 28, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 128, 28, 28], [100352, 784, 28, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 128, 28, 28])}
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

def _legacy_fold(module, **params):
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
    if (params["cin"] <= 64 and params["cout"] <= 128
            and params["groups"] == 1 and params["stride"] == 1
            and params["kh"] == params["kw"] == 3 and params["padding"] == 1):
        result = _fast_weights(weight, bias)
        interleaved = params['h'] > 32 and (params['cout'] <= 8 or params['cin'] == 64)
        if interleaved or (params['h'] > 32 and params['cin'] <= 64):
            rows = result['weights'][:-1]
            if interleaved:
                rows = rows.double()
            _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exp.double() - 6)
            high = (rows / step).round().clamp(-63, 63) * step
            low = rows - high
            if interleaved:
                first = 1 + 10 * params['cout']
                last = first + 5 * params['cout']
                high[first + 4 * params['cout']:last, 64:] = low[first + 4 * params['cout']:last, :64]
            digits = (torch.stack((high, low), dim=1).reshape(-1, 128),) if interleaved else (high, low)
            result['weights'] = torch.cat((*digits, rows.new_zeros((1, 128))))
        return result
    cout, cin, kh, kw = weight.shape
    groups = params["groups"]
    total_cin = params["cin"]
    dw = groups == total_cin == cout
    width = params["in0_d3"]
    if (False and width > 128 and width % 8 == 0 and width == 2 * params["out0_d3"]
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
    reuse = False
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
    if (cin == 128 and cout % 128 == 0 and groups == 1 and params['stride'] == 1
            and kh == kw == 3 and params['padding'] == 1):
        block_rows = 1 + kh * kw * cin
        compact = []
        for start in range(0, len(rows), block_rows):
            compact.extend((high[start:start + 1], rows[start:start + 1] - high[start:start + 1],
                            rows[start + 1:start + block_rows]))
        return {'weights': torch.cat((*compact, rows.new_zeros((1, 128))))}
    result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    if (cin == 64 and cout == 64 and height == width == 56 and kh == kw == 3
            and groups == 1 and params['stride'] == 1 and params['padding'] == 1):
        taps = result[2:].reshape(3, 3, cin, 2, 128).permute(1, 2, 0, 3, 4).reshape(-1, 128)
        result = torch.cat((result, taps))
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


def _staged_fold(module, **params):
    if hasattr(module, 'weight'):
        weight = module.weight.double()
        bias = module.bias.double() if params['bias'] else weight.new_zeros(weight.shape[0])
    else:
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double() * scale[:, None, None, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        if params['bias'] and getattr(module, 'op0_bias', None) is not None:
            bias = bias + module.op0_bias.double() * scale

    co, ci, kh, kw = weight.shape
    h, oh = params['in0_d2'], params['out0_d2']
    stride, padding = params['stride'], params['padding']
    parts = (h + 127) // 128
    tiles = ((oh - 1) * stride) // 128 + 1
    active = torch.arange(128, device=weight.device)
    masks = []
    for t in range(tiles):
        for y in range(kh):
            dy = y - padding
            source = 128 * t + active + dy
            for p in range(parts):
                tile = t if p == 0 else t + (-1 if dy < 0 else 1)
                masks.append(((source >= max(0, 128 * tile)) &
                              (source < min(h, 128 * (tile + 1)))).to(weight.dtype))
    repeats = tiles if stride == 2 else 1
    count = repeats * kh * parts * ci
    blocks = (count + 127) // 128
    rows = weight.new_zeros((co, 1 + kw * blocks, 128))
    rows[:, 0, :] = bias[:, None]
    taps = rows[:, 1:].view(co, kw, blocks * 128)
    taps[..., :count] = weight.permute(0, 3, 2, 1)[:, :, None, :, None, :].expand(
        co, kw, repeats, kh, parts, ci).reshape(co, kw, count)
    _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    residual = rows - high
    digits = torch.stack((high, residual), dim=2).reshape(-1, 128)
    if ci >= 128 and stride == 1:
        _, exponent = torch.frexp(residual.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exponent.double() - 6)
        mid = (residual / step).round().clamp(-63, 63) * step
        taps = torch.stack((high[:, 1:], mid[:, 1:], (residual - mid)[:, 1:]), dim=2)
        digits = torch.cat((torch.stack((high[:, 0], residual[:, 0]), dim=1),
                            taps.flatten(1, 2)), dim=1).reshape(-1, 128)
    return {'weights': torch.cat((torch.stack(masks), digits))}

def fold(module, **params):
    return _legacy_fold(module, **params)
