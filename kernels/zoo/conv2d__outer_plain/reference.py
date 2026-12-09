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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 64, 64], [262144, 4096, 64, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 64, 64, 64])}
# ---- end of the frozen reference ----


def old_fold(module, **params):
    """Fuse inference batch norm and panelize each filter in channel/tap order."""
    weight = getattr(module, "op0_weight", getattr(module, "weight", None)).double()
    bias = getattr(module, "op0_bias", getattr(module, "bias", None))
    bias = bias.double() if params["bias"] and bias is not None else weight.new_zeros(weight.shape[0])
    if hasattr(module, "op1_running_var"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    if params["in0_d3"] in (64, 128):
        taps = weight.flatten(1)
        parts = [torch.nn.functional.pad(p, (0, 128 - p.shape[1]))
                 for p in taps.split(126, dim=1)]
        parts[0][:, 127] = bias
        packed = torch.stack(parts, dim=1).reshape(-1, 128)
        packed = torch.cat((packed, weight.new_zeros((1, 128))))
        masks = weight.new_zeros((20, 128))
        masks[0] = 1
        width = params["in0_d3"]
        x = torch.arange(width, device=weight.device)
        for kx in range(3):
            valid = (x + kx - 1 >= 0) & (x + kx - 1 < width)
            masks[1 + kx] = valid.repeat(128 // width)
            if width == 64:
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


def unused_fold(module, **params):
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
    cout, cin, kh, kw = weight.shape
    bias = getattr(module, 'op0_bias', getattr(module, 'bias', None))
    bias = bias.detach().double() if params['bias'] and bias is not None else weight.new_zeros(cout)
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    blocks = (cout + 127) // 128
    panel = (cin + 15) // 16 * 16
    padded = weight.new_zeros((blocks * 128, cin, kh, kw))
    padded[:cout] = weight
    raw = weight.new_zeros((blocks, 1 + kh * kw * panel, 128))
    raw[:, 0] = torch.nn.functional.pad(bias, (0, blocks * 128 - cout)).view(blocks, 128)
    raw[:, 1:].view(blocks, kh, kw, panel, 128)[:, :, :, :cin] = padded.view(blocks, 128, cin, kh, kw).permute(0, 3, 4, 2, 1)
    _, exponent = torch.frexp(raw.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent - 6)
    high = raw.sign() * (raw.abs() / step + 0.5).floor().clamp(max=63) * step
    digits = torch.stack((high, raw - high), dim=-2)
    pack = 2 if cout <= 64 else 1
    if pack > 1:
        parts = []
        for slot in range(pack):
            part = torch.zeros_like(digits)
            part[..., slot * cout:(slot + 1) * cout] = digits[..., :cout]
            parts.append(part.reshape(-1, 128))
        rows = torch.cat(parts)
    else:
        rows = digits.reshape(-1, 128)
    return {'weights': torch.cat((rows, rows.new_zeros((1, 128))))}

def previous_fold(module, **params):
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).double()
    bias = getattr(module, 'op0_bias', getattr(module, 'bias', None))
    bias = bias.double() if params['bias'] and bias is not None else weight.new_zeros(weight.shape[0])
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    cout, cin, kh, kw = weight.shape
    blocks = (cin + 127) // 128
    padded = weight.new_zeros((cout, blocks * 128, kh, kw))
    padded[:, :cin] = weight
    parts = []
    for channel in range(cout):
        b = weight.new_zeros((1, 128))
        b[0, 0] = bias[channel]
        parts.append(b)
        parts.append(padded[channel].permute(1, 2, 0).reshape(-1, 128))
    rows = torch.cat(parts)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    return {'weights': torch.cat((result, result.new_zeros((1, 128))))}

def fold(module, **params):
    weight = module.weight.detach().double()
    cout, cin, kh, kw = weight.shape
    bias = module.bias.detach().double() if params['bias'] and module.bias is not None else weight.new_zeros(cout)
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks * 128, cin, kh, kw))
    padded[:cout] = weight
    b = torch.nn.functional.pad(bias, (0, blocks * 128 - cout))
    rows = []
    for block in range(blocks):
        rows.append(b[block * 128:(block + 1) * 128].reshape(1, 128))
        rows.append(padded[block * 128:(block + 1) * 128].permute(2, 3, 1, 0).reshape(-1, 128))
    rows = torch.cat(rows)
    _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    remainder = rows - high
    _, exp2 = torch.frexp(remainder.abs().amax(dim=-1, keepdim=True))
    step2 = torch.exp2(exp2 - 6)
    mid = (remainder / step2).round().clamp(-63, 63) * step2
    digits = torch.stack((high, mid, remainder - mid), dim=1).reshape(-1, 128)
    if cout <= 64:
        shifted = torch.zeros_like(digits)
        shifted[:, cout:2 * cout] = digits[:, :cout]
        digits = torch.cat((digits, shifted))
    else:
        digits = torch.cat((digits, digits.new_zeros(digits.shape)))
    return {'weights': torch.cat((digits, digits.new_zeros((1, 128))))}

def obsolete_fold(module, **params):
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
    cout, cin, kh, kw = weight.shape
    bias = getattr(module, 'op0_bias', getattr(module, 'bias', None))
    bias = bias.detach().double() if bias is not None else weight.new_zeros(cout)
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    chunks = (cin + 127) // 128
    padded = weight.new_zeros((cout, chunks * 128, kh, kw))
    padded[:, :cin] = weight
    rows = padded.permute(0, 2, 3, 1).reshape(cout, kh * kw * chunks, 128)
    _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    digits = torch.stack((high, rows - high), dim=2).reshape(cout, -1, 128)
    return {'weights': torch.cat((bias[:, None, None].expand(-1, 1, 128), digits), dim=1).reshape(-1, 128)}
