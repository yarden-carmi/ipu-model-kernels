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
    r0 = aten.conv2d.default(_v(ins[0], [1, 72, 56, 56], [225792, 3136, 56, 1], 0), module.op0_weight, None, [2, 2], [1, 1], [1, 1], 72)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 72, 28, 28], [56448, 784, 28, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 72, 28, 28], [56448, 784, 28, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 72, 28, 28])}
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
    if (False and params["h"] <= 32 and params["cin"] <= 64 and params["cout"] <= 128
            and params["groups"] == 1 and params["stride"] == 1
            and params["kh"] == params["kw"] == 3 and params["padding"] == 1):
        return _fast_weights(weight, bias)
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
    if False and cout <= 32 and kw - params["padding"] <= 4 and dw:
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


def _old_fold(module, **params):
    if hasattr(module, 'weight'):
        weight, bias = module.weight, module.bias
    else:
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double() * scale[:, None, None, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, 'op0_bias', None)
        if params['bias'] and conv_bias is not None:
            bias = bias + conv_bias.double() * scale
    co, ci, kh, kw = weight.shape
    groups = params['groups']
    total = params['in0_d1']
    panel = 128 // kw
    panels = (total + panel - 1) // panel
    taps = weight.new_zeros(co, kh, panels * panel, kw)
    for g in range(groups):
        out = slice(g * (co // groups), (g + 1) * (co // groups))
        taps[out, :, g * ci:(g + 1) * ci] = weight[out].transpose(1, 2)
    packed = weight.new_zeros(co, kh, panels, 128)
    packed[..., :panel * kw] = taps.reshape(co, kh, panels, panel * kw)
    b = weight.new_zeros(co, 1, 128)
    if bias is not None and (params['bias'] or not hasattr(module, 'weight')):
        b[:] = bias.reshape(co, 1, 1)
    rows = torch.cat((b, packed.reshape(co, -1, 128)), dim=1)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    bits = 6
    step = torch.exp2(exp.double() - bits)
    limit = (1 << bits) - 1
    high = (rows / step).round().clamp(-limit, limit) * step
    low = rows - high
    if params['stride'] == 2:
        _, low_exp = torch.frexp(low.abs().amax(dim=-1, keepdim=True))
        low_step = torch.exp2(low_exp.double() - 6)
        middle = (low / low_step).round().clamp(-63, 63) * low_step
        digits = torch.stack((high[:, 1:], middle[:, 1:], (low-middle)[:, 1:]), dim=2)
        result = torch.cat((high[:, :1], low[:, :1], digits.reshape(co, -1, 128)), dim=1)
    else:
        result = torch.stack((high, low), dim=2)
    result = result.reshape(-1, 128)
    return {'weights': torch.cat((result.new_zeros(1, 128), result))}

def _previous_fold(module, **params):
    if hasattr(module, 'weight'):
        weight = module.weight
        bias = module.bias if params['bias'] else weight.new_zeros(weight.shape[0])
    else:
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double() * scale[:, None, None, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, 'op0_bias', None)
        if params['bias'] and conv_bias is not None:
            bias = bias + conv_bias.double() * scale
    co, ci, kh, kw = weight.shape
    groups = params['groups']
    if params['cin'] <= 64 and co <= 128 and groups == 1 and params['stride'] == 1 and kh == kw == 3 and params['padding'] == 1:
        result = _fast_weights(weight, bias)
        interleaved = params['h'] > 32 and (co <= 8 or params['cin'] == 64)
        if params['h'] > 32:
            rows = result['weights'][:-1].double() if interleaved else result['weights'][:-1]
            _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exp.double() - 6)
            high = (rows / step).round().clamp(-63, 63) * step
            low = rows - high
            if interleaved:
                first = 1 + 10 * co
                high[first + 4 * co:first + 5 * co, 64:] = low[first + 4 * co:first + 5 * co, :64]
            digits = (torch.stack((high, low), dim=1).reshape(-1, 128),) if interleaved else (high, low)
            result['weights'] = torch.cat((*digits, rows.new_zeros((1, 128))))
        return result
    depthwise = groups == params['cin'] == co
    if not depthwise and groups != 1:
        expanded = weight.new_zeros((co, params['cin'], kh, kw))
        for g in range(groups):
            expanded[g * (co // groups):(g + 1) * (co // groups), g * ci:(g + 1) * ci] = weight[g * (co // groups):(g + 1) * (co // groups)]
        weight = expanded
        ci = params['cin']
    blocks = (co + 127) // 128
    padded = weight.new_zeros((blocks * 128, ci, kh, kw))
    padded[:co] = weight
    b = weight.new_zeros(blocks * 128)
    b[:co] = bias
    rows = []
    for block in range(blocks):
        rows.append(b[block * 128:(block + 1) * 128].reshape(1, 128))
        rows.append(padded[block * 128:(block + 1) * 128].permute(2, 3, 1, 0).reshape(-1, 128))
    rows = torch.cat(rows)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    if depthwise and params['stride'] == 2 and co <= 128 and kh == kw == 3 and params['padding'] == 1 and params['in0_d2'] > 2 and params['in0_d3'] > 2 and params['out0_d2'] * 2 == params['in0_d2'] and params['out0_d3'] * 2 == params['in0_d3']:
        high[0] = rows[0]
    if ci == 128 and co % 128 == 0 and groups == 1 and params['stride'] == 1 and kh == kw == 3 and params['padding'] == 1:
        block_rows = 1 + kh * kw * ci
        compact = []
        for start in range(0, len(rows), block_rows):
            compact.extend((high[start:start+1], rows[start:start+1] - high[start:start+1], rows[start+1:start+block_rows]))
        return {'weights': torch.cat((*compact, rows.new_zeros((1, 128))))}
    result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    if not depthwise:
        result = torch.cat((result, result.new_zeros((1, 128))))
    return {'weights': result}


def _spatial_fold(module, **params):
    if hasattr(module, 'weight'):
        weight = module.weight.double()
        bias = module.bias if params['bias'] else None
    else:
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double() * scale[:, None, None, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, 'op0_bias', None)
        if params['bias'] and conv_bias is not None:
            bias = bias + conv_bias.double() * scale
    co, ci, kh, kw = weight.shape
    groups = params['groups']
    ib = (params['in0_d1'] + 127) // 128
    taps = weight.new_zeros((co, kh, kw, ib * 128))
    for g in range(groups):
        out = slice(g * (co // groups), (g + 1) * (co // groups))
        taps[out, :, :, g * ci:(g + 1) * ci] = weight[out].permute(0, 2, 3, 1)
    b = weight.new_zeros((co, 1, 128))
    if bias is not None:
        b[:, 0, 0] = bias
    rows = torch.cat((b, taps.reshape(co, -1, 128)), dim=1)
    _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    return {'weights': torch.stack((high, rows - high), dim=2).reshape(-1, 128)}

def fold(module, **params):
    if hasattr(module, 'weight'):
        weight = module.weight.double()
        bias = module.bias if params['bias'] else None
    else:
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double() * scale[:, None, None, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, 'op0_bias', None)
        if conv_bias is not None and params['bias']:
            bias = bias + conv_bias.double() * scale
    co, ci, kh, kw = weight.shape
    groups = params['groups']
    channels = params['in0_d1']
    ib = (channels + 127) // 128
    taps = weight.new_zeros(co, kh, kw, ib * 128)
    if groups == channels == co and ib == 1:
        taps[..., 0] = weight[:, 0]
    else:
        for g in range(groups):
            out = slice(g * (co // groups), (g + 1) * (co // groups))
            taps[out, :, :, g * ci:(g + 1) * ci] = weight[out].permute(0, 2, 3, 1)
    b = weight.new_zeros((co, 1, 128))
    if bias is not None:
        b[:, 0, 0] = bias
    rows = torch.cat((b, taps.reshape(co, -1, 128)), dim=1)
    _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    return {'weights': torch.stack((high, rows - high), dim=2).reshape(-1, 128)}
