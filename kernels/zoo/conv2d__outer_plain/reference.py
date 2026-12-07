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
    r0 = aten.conv2d.default(_v(ins[0], [1, 512, 7, 7], [25088, 49, 7, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 512, 7, 7], [25088, 49, 7, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 512, 7, 7])}
# ---- end of the frozen reference ----


def fold(module, **params):
    scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
    weight = module.op0_weight.double() * scale[:, None, None, None]
    bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    cout, cin, kh, kw = weight.shape
    groups = params['groups']
    if cin <= 64 and cout <= 128 and groups == 1 and params['stride'] == 1 and kh == kw == 3 and params['padding'] == 1:
        rows = [torch.nn.functional.pad(bias, (0, 128-cout)).reshape(1, 128)]
        for y in (-1, 0, 1):
            for x in (-1, 0, 1):
                taps = [(dy+1, dx+1) for dy in (-1, 0, 1) for dx in (-1, 0, 1) if (not y or dy != y) and (not x or dx != x)]
                for i in range(0, len(taps), 2):
                    block = weight.new_zeros((cout, 128))
                    for half, (dy, dx) in enumerate(taps[i:i+2]):
                        block[:, 64*half:64*half+cin] = weight[:, :, dy, dx]
                    rows.append(block)
        rows = torch.cat(rows)
        interleaved = params['h'] > 32 and (cout <= 8 or cin == 64)
        if params['h'] > 32:
            _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exp.double() - 6)
            high = (rows / step).round().clamp(-63, 63) * step
            low = rows - high
            if interleaved:
                first = 1 + 10 * cout
                last = first + 5 * cout
                high[first + 4 * cout:last, 64:] = low[first + 4 * cout:last, :64]
                rows = torch.stack((high, low), dim=1).reshape(-1, 128)
            else:
                rows = torch.cat((high, low))
        return {'weights': torch.cat((rows, rows.new_zeros((1, 128))))}
    depthwise = groups == params['cin'] == cout
    if not depthwise and groups != 1:
        expanded = weight.new_zeros((cout, params['cin'], kh, kw))
        outputs = cout // groups
        for group in range(groups):
            expanded[group*outputs:(group+1)*outputs, group*cin:(group+1)*cin] = weight[group*outputs:(group+1)*outputs]
        weight = expanded
        cin = params['cin']
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks*128, cin, kh, kw))
    padded[:cout] = weight
    b = weight.new_zeros(blocks*128)
    b[:cout] = bias
    rows = []
    for block in range(blocks):
        rows.append(b[block*128:(block+1)*128].reshape(1, 128))
        rows.append(padded[block*128:(block+1)*128].permute(2, 3, 1, 0).reshape(-1, 128))
    rows = torch.cat(rows)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    if False:
        block_rows = 1 + kh*kw*cin
        compact = []
        for start in range(0, len(rows), block_rows):
            compact.extend((high[start:start+1], rows[start:start+1]-high[start:start+1], rows[start+1:start+block_rows]))
        return {'weights': torch.cat((*compact, rows.new_zeros((1, 128))))}
    result = torch.stack((high, rows-high), dim=1).reshape(-1, 128)
    if not depthwise:
        result = torch.cat((result, result.new_zeros((1, 128))))
    return {'weights': result}
