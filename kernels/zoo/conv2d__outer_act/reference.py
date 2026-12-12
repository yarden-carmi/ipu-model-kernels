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
    r0 = aten.conv2d.default(_v(ins[0], [1, 256, 62, 82], [1301504, 5084, 82, 1], 0), module.op0_const0)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu.default(_v(op0, [1, 256, 60, 80], [1228800, 4800, 80, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 256, 60, 80])}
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

def _old_fold(module, **params):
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
        if params['h'] > 32:
            rows = result['weights'][:-1].double()
            _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exp - 6)
            high = (rows / step).round().clamp(-63, 63) * step
            low = rows - high
            if params['cout'] <= 8 or params['cin'] == 64:
                first = 1 + 14 * params['cout']
                last = first + params['cout']
                high[first:last, 64:] = low[first:last, :64]
                digits = torch.stack((high, low), dim=1).reshape(-1, 128)
            else:
                digits = torch.cat((high, low))
            result['weights'] = torch.cat((digits, rows.new_zeros((1, 128))))
        return result
    cout, cin, kh, kw = weight.shape
    groups = params["groups"]
    total_cin = params["cin"]
    dw = groups == total_cin == cout
    if not dw and groups != 1:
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
    for block in range(blocks):
        rows.append(b[block * 128:(block + 1) * 128].reshape(1, 128))
        rows.append(padded[block * 128:(block + 1) * 128].permute(2, 3, 1, 0).reshape(-1, 128))
    rows = torch.cat(rows)
    def digit(values):
        _, exp = torch.frexp(values.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 6)
        return (values / step).round().clamp(-63, 63) * step
    high = digit(rows)
    if (dw and params['stride'] == 2 and cout <= 128 and kh == kw == 3
            and params['padding'] == 1 and params['in0_d2'] > 2 and params['in0_d3'] > 2
            and params['out0_d2'] * 2 == params['in0_d2']
            and params['out0_d3'] * 2 == params['in0_d3']):
        high[0] = rows[0]
    if (dw and cout <= 128 and kh == kw == 3 and params['padding'] == 1
            and params['in0_d2'] > 2 and params['in0_d3'] > 2
            and (params['stride'] == 1 or (params['out0_d2'] * 2 == params['in0_d2']
                                          and params['out0_d3'] * 2 == params['in0_d3']))):
        high = high.reshape(10, 128)
        high[0] = rows[0]
        singles = (7,) if cout <= 32 else (
            (0, 1, 2, 3, 5, 6, 7, 8) if params['stride'] == 1 else (0, 2, 3, 5, 6, 8))
        for tap in singles:
            high[1 + tap] = rows[1 + tap]
    if cin == 128 and cout % 128 == 0 and groups == 1 and params['stride'] == 1 and kh == kw == 3 and params['padding'] == 1:
        compact = []
        for block in rows.reshape(blocks, 1 + kh * kw * cin, 128):
            hi = digit(block[:1])
            compact.extend((hi, block[:1] - hi, block[1:]))
        result = torch.cat(compact)
    else:
        result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    return {'weights': result if dw else torch.cat((result, result.new_zeros((1, 128))))}


def _outer_fold(module, **params):
    weight = module.weight.detach().double()
    cout, cin, kh, kw = weight.shape
    bias = getattr(module, 'bias', None)
    bias = bias.detach().double() if params['bias'] and bias is not None else weight.new_zeros(cout)
    if (cin == 1 and params['groups'] == 1 and kh == kw == 3
            and params['stride'] == 1 and params['padding'] == 0
            and params['in0_d2'] <= 128 and params['out0_d2'] <= 128
            and params['in0_d2'] == params['out0_d2'] + 2
            and params['in0_d3'] == params['out0_d3'] + 2):
        taps = weight[:, 0].transpose(1, 2).reshape(cout, 9)
        values = torch.cat((bias[:, None], taps), dim=1)
        rows = weight.new_zeros((cout, 14, 128))
        rows[:, :10] = values[:, :, None]
        return {'weights': rows.reshape(-1, 128)}
    raw = weight.new_zeros((cout, 1 + cin, 128))
    raw[:, 0, 0] = bias
    raw[:, 1:, :kh * kw] = weight.reshape(cout, cin, kh * kw)
    _, exponent = torch.frexp(raw.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent - 5)
    high = (raw / step).round().clamp(-31, 31) * step
    rows = torch.stack((high, raw - high), dim=2).reshape(cout, -1, 128)
    rows = torch.cat((rows, weight.new_zeros((cout, 10, 128))), dim=1)
    return {'weights': rows.reshape(-1, 128)}

def _prior_fold(module, **params):
    if hasattr(module, 'weight'):
        weight = module.weight.double()
        bias = module.bias.double() if params['bias'] else weight.new_zeros(weight.shape[0])
    else:
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double() * scale[:, None, None, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, 'op0_bias', None)
        if params['bias'] and conv_bias is not None:
            bias = bias + conv_bias.double() * scale
    rows = weight.new_zeros((weight.shape[0], 3, 128))
    _, bexp = torch.frexp(bias.abs())
    bstep = torch.exp2(bexp.double() - 6)
    bhi = (bias / bstep).round().clamp(-63, 63) * bstep
    rows[:, 0, 0] = bhi
    taps = weight.reshape(weight.shape[0], 9)
    _, exp = torch.frexp(taps.abs().amax(dim=1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    high = (taps / step).round().clamp(-63, 63) * step
    rows[:, 1, 1:10] = high
    rows[:, 2, 1:10] = taps - high
    rows[:, 2, 0] = bias - bhi
    mask = rows.new_ones((1, 128))
    mask[0, :16] = (1 + 21 / 32) / 4
    mask[0, 16:32] = -(1 + 10 / 32) / 2
    return {'weights': torch.cat((mask, rows.reshape(-1, 128)))}


def _original_fold(module, **params):
    if hasattr(module, "op0_const0"):
        weight = module.op0_const0.double()
        bias = getattr(module, "op0_const1", None) if params["bias"] else None
        bias = bias.double() if bias is not None else weight.new_zeros(weight.shape[0])
    elif hasattr(module, "op0_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double() * scale[:, None, None, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, "op0_bias", None)
        if conv_bias is not None and params["bias"]:
            bias += conv_bias.double() * scale
    else:
        weight = module.weight.double()
        bias = getattr(module, "bias", None)
        bias = bias.double() if params["bias"] and bias is not None else weight.new_zeros(weight.shape[0])

    cout, cin, kh, kw = weight.shape
    stride, padding = params["stride"], params["padding"]
    taps = weight.new_zeros((cout, cin, kh, 16, 128))
    for phase in range(16 // stride):
        start = 3 + phase * stride - padding
        taps[:, :, :, phase, start:start + kw] = weight
    raw = torch.cat((torch.nn.functional.pad(bias[:, None, None], (0, 127)),
                     taps.reshape(cout, -1, 128)), dim=1)
    _, exponent = torch.frexp(raw.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent - 5)
    high = (raw / step).round().clamp(-31, 31) * step
    digits = torch.stack((high, raw - high), dim=2)
    if (params['cin'] == params['groups'] == cout and kh == kw == 3
            and stride == 2 and padding == 1 and params['in0_d3'] <= 128
            and params['in0_d3'] % 16 == 0
            and 2 * params['out0_d3'] == params['in0_d3']
            and 2 * params['out0_d2'] == params['in0_d2']
            and params['out0_d2'] % 2 == 0):
        width = params['in0_d3']
        vector = weight.new_zeros((cout, digits.shape[1], 2, 128))
        vector[:, 0, :, :width:2] = digits[:, 0, :, :1]
        for y in range(3):
            for x in range(3):
                v = weight[:, 0, y, x]
                _, exp = torch.frexp(v.abs())
                step = torch.exp2(exp - 5)
                high = (v / step).round().clamp(-31, 31) * step
                vector[:, 1 + 3*y + x, 0, 2 if x == 0 else 0:width:2] = high[:, None]
                vector[:, 1 + 3*y + x, 1, 2 if x == 0 else 0:width:2] = (v - high)[:, None]
        digits = vector
    digits = digits.reshape(-1, 128)
    return {"weights": torch.cat((weight.new_zeros((1, 128)), digits))}

def fold(module, **params):
    if hasattr(module, "op0_const0"):
        weight = module.op0_const0
        bias = getattr(module, "op0_const1", None) if params["bias"] else None
    elif hasattr(module, "weight"):
        weight = module.weight
        bias = getattr(module, "bias", None) if params["bias"] else None
    else:
        weight = module.op0_weight.double()
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, "op0_bias", None)
        if params["bias"] and conv_bias is not None:
            bias = bias + conv_bias.double() * scale
        weight = weight * scale[:, None, None, None]
    cout, cin, kh, kw = weight.shape
    if bias is None:
        bias = weight.new_zeros(cout)
    groups = params["groups"]
    if groups != 1:
        expanded = weight.new_zeros((cout, params["cin"], kh, kw))
        outputs = cout // groups
        for group in range(groups):
            expanded[group * outputs:(group + 1) * outputs, group * cin:(group + 1) * cin] = weight[group * outputs:(group + 1) * outputs]
        weight = expanded
        cin = params["cin"]
    chunks = (cin + 127) // 128
    padded = weight.new_zeros((cout, kh, kw, chunks * 128))
    padded[..., :cin] = weight.permute(0, 2, 3, 1)
    rows = torch.cat((bias.reshape(cout, 1, 1).expand(-1, -1, 128), padded.reshape(cout, kh * kw * chunks, 128)), dim=1)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    return {"weights": torch.stack((high, rows - high), dim=2).reshape(-1, 128)}
