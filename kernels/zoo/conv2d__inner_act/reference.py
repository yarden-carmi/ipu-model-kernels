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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 32, 32], [65536, 1024, 32, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu.default(_v(op0, [1, 64, 32, 32], [65536, 1024, 32, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 64, 32, 32])}
# ---- end of the frozen reference ----


def _fast_weights(weight, bias, paired=False):
        co, ci, _, _ = weight.shape
        padded_bias = weight.new_zeros((1, 128))
        padded_bias[0, :co] = bias
        if paired:
            padded_bias[0, 64:] = bias
        rows = [padded_bias]
        for y in (-1, 0, 1):
            for x in (-1, 0, 1):
                taps = [(dy + 1, dx + 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1)
                        if (not y or dy != y) and (not x or dx != x)]
                if paired and y == x == 0:
                    taps.remove((1, 1))
                    taps.append(None)
                for i in range(0, len(taps), 2):
                    block = weight.new_zeros((co, 128))
                    for half, tap in enumerate(taps[i:i + 2]):
                        if tap is not None:
                            dy, dx = tap
                            block[:, 64 * half:64 * half + ci] = weight[:, :, dy, dx]
                    rows.append(block)
        if paired:
            taps = [(y, x) for y in range(3) for x in range(3) if (y, x) != (1, 0)]
            for a, b in zip(taps[::2], taps[1::2]):
                rows.append(torch.cat((weight[:, :, a[0], a[1]], weight[:, :, b[0], b[1]]), dim=1))
            rows.append(torch.cat((weight[:, :, 1, 1].T, weight[:, :, 1, 0].T), dim=1))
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
    if (params["cin"] <= 64 and params["cout"] <= 128
            and params["groups"] == 1 and params["stride"] == 1
            and params["kh"] == params["kw"] == 3 and params["padding"] == 1):
        paired = (params['cin'] == params['cout'] == 64 and 16 < params['h'] <= 32
                  and params['in0_d2'] > 2 and params['in0_d3'] > 2 and params['in0_d3'] % 2 == 0)
        result = _fast_weights(weight, bias, paired)
        interleaved = params["h"] > 32 and (params["cout"] <= 8 or params["cin"] == 64)
        if interleaved or (params["h"] > 32 and params["cin"] <= 64):
            rows = result["weights"][:-1]
            if interleaved:
                rows = rows.double()
            _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exp.double() - 6)
            high = (rows / step).round().clamp(-63, 63) * step
            low = rows - high
            if interleaved:
                # Interior pixels have a final unpaired tap.  Its two digits
                # occupy the two 64-lane halves of the first digit row.
                first = 1 + 10 * params['cout']
                last = first + 5 * params['cout']
                high[first + 4 * params['cout']:last, 64:] = low[first + 4 * params['cout']:last, :64]
            digits = (torch.stack((high, low), dim=1).reshape(-1, 128),) if interleaved else (high, low)
            result["weights"] = torch.cat((*digits, rows.new_zeros((1, 128))))
        return result
    cout, cin, kh, kw = weight.shape
    groups = params["groups"]
    total_cin = params["cin"]
    depthwise = groups == total_cin == cout
    if not depthwise and groups != 1:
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
    if (depthwise and params['stride'] == 2 and cout <= 128
            and kh == kw == 3 and params['padding'] == 1
            and params['in0_d2'] > 2 and params['in0_d3'] > 2
            and params['out0_d2'] * 2 == params['in0_d2']
            and params['out0_d3'] * 2 == params['in0_d3']):
        high[0] = rows[0]
    if (cin == 128 and cout % 128 == 0 and groups == 1 and params['stride'] == 1
            and kh == kw == 3 and params['padding'] == 1):
        block_rows = 1 + kh * kw * cin
        compact = []
        for start in range(0, len(rows), block_rows):
            compact.extend((high[start:start + 1], rows[start:start + 1] - high[start:start + 1],
                            rows[start + 1:start + block_rows]))
        return {'weights': torch.cat((*compact, rows.new_zeros((1, 128))))}
    result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    if not depthwise:
        result = torch.cat((result, result.new_zeros((1, 128))))
    return {'weights': result}

def fold(module, **params):
    weight = module.weight
    bias = module.bias if params['bias'] else weight.new_zeros(64)
    rows = weight.new_zeros((578, 128))
    _, exponent = torch.frexp(bias.abs().amax())
    step = torch.exp2(exponent.double() - 6)
    high = (bias / step).round().clamp(-63, 63) * step
    rows[0, :64] = high
    rows[1, :64] = bias - high
    rows[2:, :64] = weight.permute(2, 1, 3, 0).reshape(-1, 64)
    return {'weights': torch.cat((rows, rows.new_zeros((1, 128))))}
