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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 64, 56, 56])}
# ---- end of the frozen reference ----


def packed_spatial_fold(module, **params):
    """Fuse inference batch norm and panelize each filter in channel/tap order."""
    weight = getattr(module, "op0_weight", getattr(module, "weight", None)).double()
    bias = getattr(module, "op0_bias", getattr(module, "bias", None))
    bias = bias.double() if params["bias"] and bias is not None else weight.new_zeros(weight.shape[0])
    if hasattr(module, "op1_running_var"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    if params["in0_d3"] == 64:
        taps = weight.flatten(1)
        parts = [torch.nn.functional.pad(p, (0, 128 - p.shape[1]))
                 for p in taps.split(126, dim=1)]
        parts[0][:, 127] = bias
        packed = torch.stack(parts, dim=1).reshape(-1, 128)
        packed = torch.cat((packed, weight.new_zeros((1, 128))))
        masks = weight.new_zeros((20, 128))
        masks[0] = 1
        x = torch.arange(64, device=weight.device)
        for kx in range(3):
            valid = (x + kx - 1 >= 0) & (x + kx - 1 < 64)
            masks[1 + kx] = valid.repeat(2)
            masks[4 + kx, :64] = valid
            masks[7 + kx, 64:] = valid
        return {"weights": packed, "masks": masks}
    taps = weight.flatten(1)
    panels = torch.nn.functional.pad(taps, (0, (-taps.shape[1]) % 128)).reshape(weight.shape[0], -1, 128)
    _, exponent = torch.frexp(panels.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent.double() - 6)
    high = (panels / step).round().clamp(-63, 63) * step
    digits = torch.stack((high, panels - high), dim=2).flatten(1, 2)
    width = params["out0_d3"]
    bias_row = weight.new_zeros((weight.shape[0], 1, 128))
    bias_row[:, :, :min(128, 2 * width)] = bias[:, None, None]
    if width <= 16 and width % 8 == 0:
        bias_row[:, :, 32:32 + 2 * width] = bias[:, None, None]
    rows = torch.cat((bias_row, digits), dim=1)
    x = torch.arange(width, device=weight.device)
    masks = weight.new_zeros((20, 128))
    for kx in range(3):
        valid = (x + kx - 1 >= 0) & (x + kx - 1 < params["in0_d3"])
        masks[1 + kx, :min(128, 2 * width)] = valid.repeat(1 if width > 64 else 2)
        masks[4 + kx, :width] = valid
        if width <= 64:
            masks[7 + kx, width:2 * width] = valid
    if width <= 16 and width % 8 == 0:
        masks[10:, 96:96 + 2 * width] = masks[:10, :2 * width]
    return {"weights": rows.reshape(-1, 128), "masks": masks}

def inner_plain_fold(module, **params):
    weight = module.weight.double()
    cout, cin, kh, kw = weight.shape
    bias = module.bias.double() if params['bias'] and module.bias is not None else weight.new_zeros(cout)
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks * 128, cin, kh, kw))
    padded[:cout] = weight
    b = weight.new_zeros(blocks * 128)
    b[:cout] = bias
    reuse = params['stride'] == 1 and params['padding'] == 1 and kh == kw == 3 and params['in0_d3'] <= 128
    rows = []
    for block in range(blocks):
        rows.append(b[block*128:(block+1)*128].reshape(1,128))
        order = (2,1,3,0) if reuse else (2,3,1,0)
        rows.append(padded[block*128:(block+1)*128].permute(*order).reshape(-1,128))
    rows = torch.cat(rows)
    def digit(values):
        _, exp = torch.frexp(values.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 6)
        return (values / step).round().clamp(-63,63) * step
    high = digit(rows)
    result = torch.stack((high, rows-high), dim=1).reshape(-1,128)
    width, height = params['in0_d3'], params['in0_d2']
    if reuse and cout <= 64 and 2 <= cin <= 127:
        taps = rows[1:].reshape(3,cin,3,128)
        outer = torch.cat((taps[:,:,0,:64], taps[:,:,2,:64]), dim=-1)
        outer_high = digit(outer)
        center = taps[:,:,1]
        if cin == 64 and width == 32:
            coeffs = (outer,center)
        else:
            center_high = digit(center)
            coeffs = (outer_high,outer-outer_high,center_high,center-center_high)
        return {'weights': torch.cat((result[:2], torch.stack(coeffs,dim=2).reshape(-1,128), result.new_zeros((1,128))))}
    if reuse and cin == cout == 128 and width <= 32 and 3 <= height <= 127:
        taps = padded.permute(2,3,0,1).roll(-1,dims=2).reshape(-1,128)
        result = torch.cat((result[:2],taps))
    elif reuse and (cin >= 128 or (cin == 64 and width == 32)):
        compact = 3 if cin >= 128 and width <= 64 else 1
        block_rows = 1 + kh*cin*kw
        pairs = result.view(blocks,block_rows,2,128)
        keep = torch.ones((block_rows,2),dtype=torch.bool,device=rows.device)
        for tap in (range(1,4) if compact == 3 else range(2,2+compact)):
            pairs[:,tap::3,0] = rows.view(blocks,block_rows,128)[:,tap::3]
            keep[tap::3,1] = False
        result = pairs.flatten(1,2)[:,keep.flatten()].reshape(-1,128)
        if compact == 3 and blocks == 1 and width <= 61 and 3 <= height <= 127:
            taps = result.new_zeros((3,(cin+2)//3*3,3,128))
            taps[:,:cin] = result[2:].reshape(3,cin,3,128)
            result = torch.cat((result[:2],taps.reshape(-1,128)))
    return {'weights': torch.cat((result,result.new_zeros((1,128))))}


def fold(module, **params):
    """Fold inference normalization and pack weights for cyclic row loads."""
    weight = getattr(module, "op0_weight", getattr(module, "weight", None)).double()
    bias = getattr(module, "op0_bias", getattr(module, "bias", None))
    bias = bias.double() if params['bias'] and bias is not None else weight.new_zeros(weight.shape[0])
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
        weight = weight * scale[:, None, None, None]
    cin, cout, kh, kw = (params[k] for k in ('cin', 'cout', 'kh', 'kw'))
    groups = params['groups']
    fast = cin <= 64 and cout <= 128 and groups == 1 and kh == kw == 3 and params['stride'] == params['padding'] == 1

    def high_digit(rows):
        _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 6)
        return (rows / step).round().clamp(-63, 63) * step

    if fast:
        b = weight.new_zeros((1, 128))
        b[0, :cout] = bias
        rows = [b]
        for y in (-1, 0, 1):
            for x in (-1, 0, 1):
                taps = [(dy+1, dx+1) for dy in (-1, 0, 1) for dx in (-1, 0, 1)
                        if (not y or dy != y) and (not x or dx != x)]
                for i in range(0, len(taps), 2):
                    block = weight.new_zeros((cout, 128))
                    for half, (dy, dx) in enumerate(taps[i:i+2]):
                        block[:, 64*half:64*half+cin] = weight[:, :, dy, dx]
                    rows.append(block)
        rows = torch.cat(rows)
        interleaved = params['h'] > 32 and (cout <= 8 or cin == 64)
        native = None
        if params['h'] > 32:
            high = high_digit(rows)
            low = rows - high
            if interleaved:
                if cin == 64 and cout > 8 and cout % 2 == 0:
                    native = rows.new_zeros((2 * len(rows), 128))
                    native[::2] = rows
                high[1+14*cout:1+15*cout, 64:] = low[1+14*cout:1+15*cout, :64]
            rows = torch.stack((high, low), dim=1).reshape(-1, 128) if interleaved else torch.cat((high, low))
        parts = (rows,) if native is None else (rows, native)
        return {'weights': torch.cat((*parts, rows.new_zeros((1, 128))))}

    dw = groups == cin == cout
    if groups != 1 and not dw:
        expanded = weight.new_zeros((cout, cin, kh, kw))
        for g in range(groups):
            expanded[g*(cout//groups):(g+1)*(cout//groups), g*(cin//groups):(g+1)*(cin//groups)] = weight[g*(cout//groups):(g+1)*(cout//groups)]
        weight = expanded
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks*128, *weight.shape[1:]))
    padded[:cout] = weight
    b = weight.new_zeros(blocks*128)
    b[:cout] = bias
    rows = torch.cat([part for j in range(blocks) for part in (
        b[j*128:(j+1)*128].reshape(1,128),
        padded[j*128:(j+1)*128].permute(2,3,1,0).reshape(-1,128))])
    high = high_digit(rows)
    digits = torch.stack((high, rows-high), dim=1)
    center_single = cin == cout == 128 and groups == 1 and kh == kw == 3
    if center_single:
        digits[1+4*cin:1+5*cin, 0] = rows[1+4*cin:1+5*cin]
    result = digits.reshape(-1,128)
    if not dw and not center_single:
        size = 1 + kh * kw * cin
        result = torch.cat([part for j in range(blocks) for part in (
            digits[j*size].reshape(2,128), rows[j*size+1:(j+1)*size])])
    return {'weights': result if dw else torch.cat((result, result.new_zeros((1,128))))}
