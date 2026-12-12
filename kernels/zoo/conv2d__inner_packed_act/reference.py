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
    r0 = aten.conv2d.default(_v(ins[0], [1, 88, 28, 28], [68992, 784, 28, 1], 0), module.op0_weight, None, [1, 1], [1, 1], [1, 1], 88)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 88, 28, 28], [68992, 784, 28, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 88, 28, 28], [68992, 784, 28, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 88, 28, 28])}
# ---- end of the frozen reference ----


def fold(module, **params):
    from math import gcd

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
    cout, cin, kh, kw = weight.shape
    iw, ow = params['in0_d3'], params['out0_d3']
    ip = 128 // iw
    cap = min(params['out0_d2'], 128 // ow)
    op = (cap if params['out0_d2'] % cap == 0 else 1) - (
        ow == 32 and params['out0_d2'] % 4 == 0 and params['out0_d1'] <= 96)
    ih = params['in0_d2']
    shifted = (params['stride'] == 1 and params['cin'] == params['groups'] == cout
               and iw == ow == 28 and ih == params['out0_d2'] and ih % 4 == 0)
    masks = torch.zeros((1, 128), dtype=torch.uint8)
    masks[:, 64:80] = 255  # Slot 4 leaves bias and horizontal products unmasked.
    for slot, (lo, end) in enumerate(((0, 28), (28, 112), (0, 84), (84, 112))):
        for lane in range(lo, end):
            masks[0, slot * 16 + lane // 8] |= 1 << (lane % 8)
    # Encode the bit masks through the constant loader's e2m5 format.
    exponent, mantissa = ((masks >> 5) & 3).double(), (masks & 31).double()
    decoded = torch.where(exponent < 3, (1 + mantissa / 32) * torch.exp2(-exponent), mantissa / 128)
    extras = {'masks': torch.where(masks >= 128, -decoded, decoded)}
    if (params['stride'] == 2 and params['cin'] == params['groups'] == cout
            and ip == 1 and op == 2 and ih >= 4 and ih % 4 == 0 and ow % 8 == 0):
        values = torch.cat((bias[:, None], weight.flatten(1)), dim=1)
        _, exponent = torch.frexp(values.abs())
        peak = exponent.amax(dim=1, keepdim=True)
        step = torch.exp2(torch.maximum(exponent, peak - 2).double() - 6)
        hi = (values / step).round() * step
        rows = weight.new_zeros((2 * cout + 1, 128))
        rows[:-1:2, :10] = hi
        rows[1::2, :10] = values - hi
        return {'weights': rows, **extras}
    span = 1 + (ip + 1) // ip
    weight, bias = weight.float(), bias.float()
    phase_rows = cin * span * ow * 2
    rows = weight.new_zeros((cout, 2 + ip * phase_rows, 128))

    def high_digit(values, peak):
        _, exp = torch.frexp(peak)
        step = torch.ldexp(torch.ones_like(peak), exp - 6)
        return (values / step).round().clamp(-63, 63) * step

    hi = high_digit(bias, bias.abs())
    rows[:, 0, :] = hi[:, None]
    rows[:, 1, :] = (bias - hi)[:, None]
    if shifted:
        lanes = torch.arange(128)
        for ky, shift in enumerate((-2, 0, 2)):
            x = (lanes - shift) % 128
            for kx, dx in enumerate((-1, 0, 1)):
                mask = (x < 112) & (x % iw + dx >= 0) & (x % iw + dx < iw)
                tap = weight[:, 0, ky, kx]
                hi = high_digit(tap, tap.abs())
                off = 2 + 6 * ky + 2 * kx
                rows[:, off, mask] = hi[:, None]
                rows[:, off + 1, mask] = (tap - hi)[:, None]
        return {'weights': torch.cat((rows.reshape(-1, 128), rows.new_zeros((1, 128)))), **extras}
    taps = rows[:, 2:].view(cout, ip, cin, span, ow, 2, 128)
    # Select only actual stencil lanes. Top and bottom packed rows are
    # guarded in the program, and horizontal padding has no coefficient.
    cols = torch.arange(ow)
    reuse = (params['stride'] == 1 and params['cin'] == params['groups'] == cout
             and ip == op and ip > 1 and params['in0_d2'] == params['out0_d2']
             and params['out0_d2'] % op == 0)
    if reuse and ip >= 4 and iw == ow:
        offset = 2
        extent = ((iw + 15) // 16) * 16
        top_start = ((ip - 1) * iw // 16) * 16 - 128
        for j in range(ip):
            start = top_start if j == 0 else extent if j == ip - 1 else 0
            dots = rows[:, offset:offset + ow]
            for ky in range(kh):
                pack, line = divmod(j + ky - 1, ip)
                for kx in range(kw):
                    x = cols + kx - 1
                    good = (0 <= x) & (x < iw)
                    lane = pack * 128 + line * iw + x[good] - start
                    dots[:, cols[good], lane] = weight[:, 0, ky, kx, None]
            offset += ow
        return {'weights': torch.cat((rows.reshape(-1, 128), rows.new_zeros((1, 128)))), **extras}
    for p in range(ip):
        if (p + 1) % gcd(ip, params['stride']):
            continue
        for ky in range(kh):
            src, sub = divmod(p + ky, ip)
            for kx in range(kw):
                x = cols * params['stride'] + kx - 1
                good = (0 <= x) & (x < iw)
                taps[:, p, :, src, cols[good], 0, sub * iw + x[good]] = weight[:, :, ky, kx].unsqueeze(-1)
        values = taps[:, p, :, :, :, 0, :].clone()
        hi = high_digit(values, values.abs().amax(dim=-1, keepdim=True))
        taps[:, p, :, :, :, 0, :] = hi
        taps[:, p, :, :, :, 1, :] = values - hi
        if reuse and p in (ip - 1, ip - 2):
            # A cross-pack halo contains only one horizontal stencil per dot.
            src = 0 if p == ip - 1 else 1
            taps[:, p, :, src, :, 0, :] = values[:, :, src]
            taps[:, p, :, src, :, 1, :] = 0
    return {'weights': torch.cat((rows.reshape(-1, 128), rows.new_zeros((1, 128)))), **extras}
