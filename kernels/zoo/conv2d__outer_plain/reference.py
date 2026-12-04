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
    r0 = aten.conv2d.default(_v(ins[0], [1, 96, 32, 32], [98304, 1024, 32, 1], 0), module.weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 64, 32, 32])}
# ---- end of the frozen reference ----


def unused_fold(module, **params):
    scale = module.op1_weight / torch.sqrt(module.op1_running_var + 1e-5)
    weight = module.op0_weight * scale[:, None, None, None]
    co, ci, kh, kw = weight.shape
    taps = weight.permute(0, 2, 1, 3).reshape(co, -1) * (2.0 ** -16)
    panels = torch.nn.functional.pad(taps, (0, (-taps.shape[1]) % 128)).reshape(co, -1, 128)
    seed = weight.new_zeros((co, 1, 128))
    if params.get("bias"):
        bias = module.op1_bias - module.op1_running_mean * scale
        seed[:, 0, :] = bias.reshape(-1, 1)
    if (params['in0_d3'] == params['out0_d3'] == 16 and params['stride'] == 1
        and params['padding'] == 1 and params['out0_d2'] % 8 == 0):
        direct_panels = []
        for ky in range(kh):
            for start in range(0, ci, 42):
                row = weight[:, start:start + 42, ky, :].reshape(co, -1)
                direct_panels.append(torch.nn.functional.pad(row, (0, 128 - row.shape[1])))
        panels = torch.stack(direct_panels, dim=1)
    ow = params['out0_d3']
    out_pack = (4 if ow <= 32 else 2 if ow <= 64 else 1) if params['stride'] == 1 else 1
    masks = weight.new_zeros((1 + 3 * out_pack, 128))
    x = torch.arange(128, device=weight.device)
    for kx in range(kw):
        ix = x + kx - params['padding']
        valid = (ix >= 0) & (ix < params['in0_d3'])
        if out_pack == 1:
            masks[kx + 1] = valid * (2.0 ** 16)
        else:
            for half in range(out_pack):
                masks[kx + 1 + 3 * half, half * ow:(half + 1) * ow] = valid[:ow] * (2.0 ** 16)
    if params['in0_d3'] == 64 and ow == 64 and params['stride'] == 1 and params['padding'] == 1 and params['in0_d2'] % 2 == 0:
        masks = torch.cat((masks, masks[1:4] + masks[4:7]), dim=0)
    if (params['in0_d3'] == 8 and ow == 8 and params['stride'] == 1) or (
        out_pack == 4 and params['in0_d3'] == ow and ow >= 16 and 128 % ow == 0
        and params['padding'] == 1
    ):
        combined = sum(masks[1 + 3*i:4 + 3*i] for i in range(4))
        if ow == 16 and params['padding'] == 1 and params['out0_d2'] % 8 == 0:
            combined[:, 64:] = combined[:, :64]
        masks = torch.cat((masks, combined), dim=0)
    return {"weights": torch.cat((seed, panels), dim=1).reshape(-1, 128), "masks": masks}

def winner_fold(module, **params):
    weight = module.op0_weight.to(torch.float64)
    conv_bias = getattr(module, "op0_bias", None)
    bias_value = weight.new_zeros(weight.shape[0]) if conv_bias is None else conv_bias.to(torch.float64)
    if hasattr(module, "op1_running_var"):
        scale = module.op1_weight.to(torch.float64) / torch.sqrt(module.op1_running_var.to(torch.float64) + 1e-5)
        bias_value = module.op1_bias.to(torch.float64) + (bias_value - module.op1_running_mean.to(torch.float64)) * scale
        weight = weight * scale[:, None, None, None]
    cout, cin, kh, kw = weight.shape
    compact = cin == cout and cin in (128, 256) and params['groups'] == 1 and params['stride'] == 1 and kh == kw == 3 and params['padding'] == 1
    if compact and cin == 128:
        peak = weight.abs().amax(dim=(1, 2, 3))
        exp = torch.floor(torch.log2(torch.where(peak > 0, peak, 1)))
        scale = torch.exp2(exp)
        weight = weight / scale[:, None, None, None]
        bias_value = bias_value / scale
        upper = exp >= exp.max() - 5
        restore = torch.stack((torch.where(upper, scale, 0), torch.where(upper, 0, scale))).numpy()[None]
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks * 128, cin, kh, kw))
    padded[:cout] = weight
    rows = weight.new_zeros((blocks, 1 + kh * kw * cin, 128))
    rows[:, 1:] = padded.reshape(blocks, 128, cin, kh, kw).permute(0, 3, 4, 2, 1).reshape(blocks, kh * kw * cin, 128)
    bias = weight.new_zeros(blocks * 128)
    bias[:cout] = bias_value
    rows[:, 0] = bias.reshape(blocks, 128)
    import numpy as np
    values = rows.numpy()
    step = np.exp2(np.frexp(np.max(np.abs(values), axis=-1, keepdims=True))[1] - 6.)
    hi = np.sign(values) * np.minimum(np.floor(np.abs(values) / step + 0.5), 63) * step
    if compact:
        v = values[:, 1:].reshape(blocks, kh * kw, cin // 128, 128, 128)
        h = hi[:, 1:].reshape(blocks, kh * kw, cin // 128, 128, 128)
        split = 42 if cin == 128 else 8
        single = v[:, :, :, split:]
        if cin == 128:
            steps = np.exp2(np.frexp(np.max(np.abs(single), axis=-1, keepdims=True))[1] - 7.)
            quant = np.rint(single / steps).clip(-127, 127) * steps
            fine = np.rint(2 * single / steps).clip(-127, 127) * (steps / 2)
            use_fine = np.sum((single - fine)**2, axis=-1, keepdims=True) < np.sum((single - quant)**2, axis=-1, keepdims=True)
            single = np.where(use_fine, fine, single)
        taps = np.concatenate((np.stack((h[:, :, :, :split], (v-h)[:, :, :, :split]), axis=4).reshape(blocks, kh * kw, cin // 128, 2 * split, 128), single), axis=3).reshape(blocks, -1, 128)
        extra = restore if cin == 128 else np.zeros((blocks, 0, 128))
        return {"weights": np.concatenate((hi[:, :1], (values - hi)[:, :1], taps, extra, np.zeros((blocks, kh * kw * (cin - split * (cin // 128)) - extra.shape[1], 128))), axis=1)}
    return {"weights": np.stack((hi, values - hi), axis=-2).reshape(blocks, -1, 128)}

def fold(module, **params):
    if params['h'] in (28, 56) and params['cin'] <= 64 and params['cout'] <= 128 and params['kh'] == params['kw'] == 3 and params['stride'] == params['padding'] == 1:
        weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
        cin, cout, groups = (params[k] for k in ('cin', 'cout', 'groups'))
        bias = getattr(module, 'op0_bias', getattr(module, 'bias_vec', getattr(module, 'bias', None)))
        bias = weight.new_zeros(cout) if bias is None else bias.detach().double()
        if hasattr(module, 'op1_running_var'):
            scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
            weight = weight * scale[:, None, None, None]
            bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
        taps = weight.new_zeros((3, 3, cout, 64))
        ni, no = cin // groups, cout // groups
        for g in range(groups):
            out = slice(g * no, (g + 1) * no)
            chans = slice(g * ni, (g + 1) * ni)
            taps[:, :, out, chans] = weight[out].permute(2, 3, 0, 1)
        bias = torch.nn.functional.pad(bias, (0, 128 - cout))[None]
        def digit(rows):
            _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exponent.double() - 7)
            high = (rows / step).round().clamp(-127, 127) * step
            narrow = (rows / (step / 2)).round().clamp(-127, 127) * (step / 2)
            return torch.where(((rows - narrow)**2).sum(-1, keepdim=True) < ((rows - high)**2).sum(-1, keepdim=True), narrow, high)
        high_bias = digit(bias)
        pairs = [((0, 1), (2, 1)), ((1, 0), (1, 2)), ((0, 2), (2, 0)), ((0, 0), (2, 2))]
        rows = []
        for i, (a, b) in enumerate(pairs):
            raw = torch.cat((taps[a], taps[b]), -1)
            high = digit(raw)
            rows.append(torch.stack((high, raw - high), 1).flatten(0, 1) if i < 3 else high)
        center = taps[1, 1]
        high = digit(center)
        rows.append(torch.cat((high, 64 * (center - high)), -1))
        return {'weights': torch.cat((high_bias, bias - high_bias, *rows, bias * 0))}
    weight = getattr(module, 'weight', getattr(module, 'op0_weight', None))
    co, ci, kh, kw = weight.shape
    chunks = (ci + 127) // 128
    blocks = (co + 127) // 128
    dot = ci != 64 and (co < ci or co <= 32) and co <= 128
    panel = chunks * co if dot else (ci + 15) // 16 * 16
    rows = weight.new_zeros((blocks, 1 + kh * kw * panel, 128))
    if dot:
        padded = weight.new_zeros((co, chunks * 128, kh, kw))
        padded[:, :ci] = weight
        rows[0, 1:] = padded.view(co, chunks, 128, kh, kw).permute(3, 4, 1, 0, 2).reshape(-1, 128)
    else:
        padded = weight.new_zeros((blocks * 128, ci, kh, kw))
        padded[:co] = weight
        rows[:, 1:].view(blocks, kh, kw, panel, 128)[:, :, :, :ci] = padded.view(blocks, 128, ci, kh, kw).permute(0, 3, 4, 2, 1)
    if params.get('bias'):
        bias = getattr(module, 'bias_vec', getattr(module, 'bias', None))
        rows[:, 0] = torch.nn.functional.pad(bias.reshape(-1), (0, blocks * 128 - co)).view(blocks, 128)
    return {'weights': rows.reshape(-1, 128)}
