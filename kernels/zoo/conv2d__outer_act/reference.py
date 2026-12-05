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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 64, 56, 56], [200704, 3136, 56, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 64, 56, 56])}
# ---- end of the frozen reference ----


def fold(module, **p):
    """Fold batch normalization and pack the convolution's constant rows."""
    if hasattr(module, 'op0_weight'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        w = module.op0_weight.double() * scale[:, None, None, None]
        b = module.op1_bias.double() - module.op1_running_mean.double() * scale
        if getattr(module, 'op0_bias', None) is not None:
            b = b + module.op0_bias.double() * scale
    else:
        w, b = module.weight.double(), module.bias.double() if p['bias'] else module.weight.new_zeros(p['cout'])
    co, ci, kh, kw = w.shape
    groups = p['groups']
    depthwise = groups == p['in0_d1'] == co

    def digit(rows):
        _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp - 6)
        return (rows / step).round().clamp(-63, 63) * step

    if p['stride'] == 2 and ci <= 128 and co == 128 and groups == 1 and kh == kw == 3 and p['padding'] == 1 and min(p['in0_d2'], p['in0_d3']) > 2:
        # Keep BN out of the weight quantizer. Apply its affine transform
        # once per pixel instead of rounding the scaled weights at every tap.
        if hasattr(module, 'op0_weight'):
            w = module.op0_weight.double()
            gain = scale.reshape(1, 128)
        else:
            gain = w.new_ones((1, 128))
        b = b.reshape(1, 128)
        gh, bh = digit(gain), digit(b)
        return {'weights': torch.cat((gh, gain-gh, bh, b-bh, w.permute(2, 3, 1, 0).reshape(-1, 128), w.new_zeros((1, 128))))}

    if ci <= 64 and co <= 128 and groups == 1 and p['stride'] == 1 and kh == kw == 3 and p['padding'] == 1:
        bias = w.new_zeros((1, 128))
        bias[0, :co] = b
        rows = [bias]
        for y in (-1, 0, 1):
            for x in (-1, 0, 1):
                taps = [(dy + 1, dx + 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1)
                        if (not y or dy != y) and (not x or dx != x)]
                for i in range(0, len(taps), 2):
                    block = w.new_zeros((co, 128))
                    for half, (dy, dx) in enumerate(taps[i:i+2]):
                        block[:, 64*half:64*half+ci] = w[:, :, dy, dx]
                    rows.append(block)
        rows = torch.cat(rows)
        interleaved = p['h'] > 32 and (co <= 8 or ci == 64)
        if p['h'] > 32:
            high = digit(rows)
            low = rows - high
            if interleaved:
                high[1+14*co:1+15*co, 64:] = low[1+14*co:1+15*co, :64]
                rows = torch.stack((high, low), dim=1).reshape(-1, 128)
            else:
                rows = torch.cat((high, low))
        return {'weights': torch.cat((rows, w.new_zeros((1, 128))))}

    if not depthwise and groups != 1:
        expanded = w.new_zeros((co, p['cin'], kh, kw))
        outputs = co // groups
        for g in range(groups):
            expanded[g*outputs:(g+1)*outputs, g*ci:(g+1)*ci] = w[g*outputs:(g+1)*outputs]
        w, ci = expanded, p['cin']
    blocks = (co + 127) // 128
    padded = w.new_zeros((blocks*128, ci, kh, kw))
    padded[:co] = w
    bias = w.new_zeros(blocks*128)
    bias[:co] = b
    rows = torch.cat([part for i in range(0, blocks*128, 128)
                      for part in (bias[i:i+128].reshape(1, 128),
                                   padded[i:i+128].permute(2, 3, 1, 0).reshape(-1, 128))])
    high = digit(rows)
    if depthwise and p['stride'] == 2 and co <= 128 and kh == kw == 3 and p['padding'] == 1 and min(p['in0_d2'], p['in0_d3']) > 2 and p['out0_d2']*2 == p['in0_d2'] and p['out0_d3']*2 == p['in0_d3']:
        high[0] = rows[0]
    if ci == 128 and co % 128 == 0 and groups == 1 and p['stride'] == 1 and kh == kw == 3 and p['padding'] == 1:
        block = 1 + kh*kw*ci
        result = torch.cat([part for i in range(0, len(rows), block)
                            for part in (high[i:i+1], rows[i:i+1]-high[i:i+1], rows[i+1:i+block])])
    else:
        result = torch.stack((high, rows-high), dim=1).reshape(-1, 128)
    return {'weights': result if depthwise else torch.cat((result, rows.new_zeros((1, 128))))}
