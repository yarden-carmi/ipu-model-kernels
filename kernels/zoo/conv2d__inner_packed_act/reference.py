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
    if (params['cin'] <= 64 and params['cout'] <= 128 and params['groups'] == 1
            and params['stride'] == 1 and params['kh'] == params['kw'] == 3 and params['padding'] == 1):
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
    groups = params['groups']
    total_cin = params['cin']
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
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 5)
    high = (rows / step).round().clamp(-31, 31) * step
    if cin == 256 and cout == 512 and params['stride'] == 2 and groups == 1 and kh == kw == 3:
        step = torch.exp2(exp.double() - 7)
        high = (rows / step).round().clamp(-127, 127) * step
        result = []
        block_rows = 1 + kh * kw * cin
        for start in range(0, len(rows), block_rows):
            result.extend((high[start:start + 1], rows[start:start + 1] - high[start:start + 1]))
            for tap in range(kh * kw):
                for channel in range(cin):
                    i = start + 1 + tap * cin + channel
                    result.append(high[i:i+1])
                    if channel % 128 < 80:
                        result.append(rows[i:i+1] - high[i:i+1])
        return {'weights': torch.cat((*result, rows.new_zeros((1, 128))))}
    if (depthwise and params['stride'] == 2 and cout <= 128 and kh == kw == 3
            and params['padding'] == 1 and params['in0_d2'] > 2 and params['in0_d3'] > 2
            and params['out0_d2'] * 2 == params['in0_d2'] and params['out0_d3'] * 2 == params['in0_d3']):
        pass
    if (cin == 128 and cout % 128 == 0 and groups == 1 and params['stride'] == 1
            and kh == kw == 3 and params['padding'] == 1):
        block_rows = 1 + kh * kw * cin
        compact = []
        for start in range(0, len(rows), block_rows):
            compact.extend((high[start:start + 1], rows[start:start + 1] - high[start:start + 1], rows[start + 1:start + block_rows]))
        return {'weights': torch.cat((*compact, rows.new_zeros((1, 128))))}
    residual = rows - high
    if depthwise and cout <= 128 and kh == kw == 3:
        _, e = torch.frexp(residual.abs().amax(dim=-1, keepdim=True))
        step2 = torch.exp2(e.double() - 5)
        middle = (residual / step2).round().clamp(-31, 31) * step2
        result = torch.cat((torch.stack((high, middle), dim=1).reshape(-1, 128), residual - middle))
    else:
        result = torch.stack((high, residual), dim=1).reshape(-1, 128)
    if not depthwise:
        result = torch.cat((result, result.new_zeros((1, 128))))
    return {'weights': result}


def fold(module, **params):
    if not params['groups'] == params['cin'] == params['cout']:
        raise ValueError('only multiplier-one depthwise convolution is supported')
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

    values = torch.cat((bias[:, None], weight.reshape(-1, 9)), dim=1)
    p = max(1, 128 // params['in0_d3'])
    radix = params['stride'] == 2 and p <= 2 and params['in0_d2'] % p == 0
    if radix:
        values = torch.nn.functional.pad(values.T, (0, 128 - weight.shape[0]))
    _, exp = torch.frexp(values.abs().amax(dim=1, keepdim=True))
    step = torch.exp2(exp.double() - 5)
    high = (values / step).round().clamp(-31, 31) * step
    residual = values - high
    _, exp = torch.frexp(residual.abs().amax(dim=1, keepdim=True))
    step = torch.exp2(exp.double() - 5)
    middle = (residual / step).round().clamp(-31, 31) * step
    if radix:
        planes = torch.stack((high, residual), dim=1).flatten(0, 1)
        return {'weights': torch.nn.functional.pad(planes, (0, 0, 0, 1))}
    return {'weights': torch.nn.functional.pad(
        torch.stack((high, middle, residual - middle), dim=2).flatten(1),
        (0, 98, 0, 1))}
