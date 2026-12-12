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
    r0 = aten.conv2d.default(_v(ins[0], [1, 96, 32, 32], [98304, 1024, 32, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 96, 32, 32], [98304, 1024, 32, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.silu_.default(_v(op1, [1, 96, 32, 32], [98304, 1024, 32, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 96, 32, 32])}
# ---- end of the frozen reference ----


def _old_fold(module, **params):
    import numpy as np
    w = module.weight.double().unsqueeze(2)
    cout, ni, kh, kw = w.shape
    cin, groups = params['cin'], params['groups']
    bias = getattr(module, 'bias', None)
    bias = w.new_zeros(cout) if bias is None else bias.double()
    assert groups == 1 and kh == 1, 'this program handles groups=1, kh=1'
    taps = w.permute(2, 3, 1, 0).reshape(-1, cout)
    chunks = (cout + 127) // 128
    rows = torch.cat((bias[None], taps)).numpy()
    rows = np.pad(rows, ((0, 0), (0, chunks*128 - cout)))
    rows = rows.reshape(-1, chunks, 128).transpose(1, 0, 2)
    area = params['in0_d2']
    peak_exp = np.frexp(np.max(np.abs(rows), axis=-1, keepdims=True))[1] - 1
    element_exp = np.frexp(np.abs(rows))[1] - 1
    step = np.exp2(np.maximum(element_exp, peak_exp - 6) - 4.)
    hi = np.sign(rows) * np.floor(np.abs(rows) / step + 0.5) * step
    parts = [hi[:, :1], rows[:, :1] - hi[:, :1]]
    if (params['stride'] == 1 and kw == 3 and params['padding'] == 1
            and cin <= 128 and params['out0_d2'] % 2 == 0 and chunks >= 2):
        from itertools import product
        a, b, c = np.split(rows[:, 1:], 3, axis=1)
        def grid(t):
            return np.exp2(np.frexp(np.max(abs(t), axis=-1, keepdims=True))[1] - 7.)

        def rnd(t, g):
            return np.sign(t) * np.minimum(np.floor(abs(t)/g + 0.5), 127) * g

        orig = (a,b,c)
        ga,gb,gc = map(grid, orig)
        gd,ge = grid(rnd(a,ga)-rnd(b,gb)), grid(rnd(c,gc)-rnd(b,gb))
        best = np.full_like(a, np.inf)
        pick = [np.empty_like(a) for _ in orig]
        for offsets in product((0,1), repeat=3):
            x,y,z = [np.clip(np.floor(t/g)+d,-127,127)*g
                     for t,g,d in zip(orig,(ga,gb,gc),offsets)]
            loss = (x-a)**2 + (z-c)**2 + 2*(y-b)**2 + (rnd(x-y,gd)+y-a)**2 + (rnd(z-y,ge)+y-c)**2
            take = loss < best
            best = np.where(take, loss, best)
            pick = [np.where(take, t, old) for t,old in zip((x,y,z),pick)]
        direct = min(cin//3, 30)
        for t, q in zip(orig, pick):
            q[:, :direct] = t[:, :direct]
        rows[:, 1:] = np.concatenate(pick, axis=1)
    for t in range(kh * kw):
        for c in range((cin + 127)//128):
            n = min(128, cin - 128*c)
            single = n
            start = 1 + t*cin + 128*c
            if t % kw == 0 or area >= 512:
                parts.append(rows[:, start:start+single])
                sl = slice(start+single, start+n)
                parts.append(np.stack((hi[:, sl], rows[:, sl] - hi[:, sl]), axis=2).reshape(chunks, -1, 128))
            else:
                sl = slice(start, start+n-single)
                parts.append(np.stack((hi[:, sl], rows[:, sl] - hi[:, sl]), axis=2).reshape(chunks, -1, 128))
                parts.append(rows[:, start+n-single:start+n])
    clamp = np.full((1, 128), -3.75)
    return {'weights': np.concatenate((clamp, np.concatenate(parts, axis=1).reshape(-1, 128)))}


def _spatial_fold(module, **params):
    import numpy as np
    fused = not hasattr(module, 'weight')
    w = (module.op0_weight if fused else module.weight).double()
    if w.ndim == 3:
        w = w.unsqueeze(2)
    cout, ni, kh, kw = w.shape
    cin, groups = params['cin'], params['groups']
    bias = getattr(module, 'op0_bias' if fused else 'bias', None)
    bias = w.new_zeros(cout) if bias is None else bias.double()
    if fused:
        scale = module.op1_weight.double() / (module.op1_running_var.double() + 1e-5).sqrt()
        w = w * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    stride = params['stride']
    ow, pad = params['out0_d3'], params['padding']
    width = params['in0_d3']
    fast = (stride == 2 and ow == 64 and cin == groups == cout
            and 127 <= width <= 130 and kw <= 3 and pad <= 1
            and params['out0_d2'] % 2 == 0)
    packed = width < 64
    paired_tile = (fast and kh == kw == 3 and width == 130 - 2 * pad
                   and params['in0_d2'] == 2 * params['out0_d2'] + 1 - pad)
    vector = not packed and stride == 1 and ow <= 128 and ow % 64 == 0 and kw - pad <= 4
    wide = stride == 2 and 64 < ow <= 128 and (width + 127) // 128 == 2 and kw <= 4 and kw - pad <= 4
    phases = 1 if packed else kw if fast else (128 // ow) * kw if vector else 16
    rows = np.zeros((cout, 1 + ni * kh * phases, 128))
    rows[:, 0] = bias.numpy()[:, None]
    taps = rows[:, 1:].reshape(cout, ni, kh, phases, 128)
    if packed:
        taps[:, :, :, 0, :16 * kw:16] = w.numpy()
    elif fast:
        # Discard odd columns before quantization so their values cannot
        # set the scale of the temporary SiLU row.
        taps[..., ::2] = w.numpy()[..., None]
        for x in range(kw):
            dx = x - pad
            taps[:, :, :, x, :max(0, -dx)] = 0
            taps[:, :, :, x, max(0, width - dx):] = 0
    elif vector:
        for slot in range(128 // ow):
            taps[:, :, :, slot * kw:(slot + 1) * kw, slot * ow:(slot + 1) * ow] = w.numpy()[..., None]
            if width == 64 and pad:
                for x in range(kw):
                    dx = x - pad
                    lo, hi = max(0, -dx), min(ow, width - dx)
                    taps[:, :, :, slot * kw + x, slot * ow:slot * ow + lo] = 0
                    taps[:, :, :, slot * kw + x, slot * ow + hi:(slot + 1) * ow] = 0
    else:
        for phase in range(16):
            taps[:, :, :, phase, phase * stride:phase * stride + kw] = w.numpy()
    def digit(row):
        peak_exp = np.frexp(np.max(np.abs(row), axis=-1, keepdims=True))[1] - 1
        # Keep narrow stride-two taps on a grid representable in e3m4.
        # The next two rows carry the residual against that grid.
        bits = 4
        step = np.exp2(peak_exp - bits)
        return np.clip(np.rint(row / step), -(2**(bits+1)-1), 2**(bits+1)-1) * step

    high = digit(rows)
    mid = digit(rows - high)
    low = digit(rows - high - mid)
    values = np.stack((high, mid, low), axis=2)
    if packed and cin == groups == cout:
        def split(row, count):
            parts = []
            for _ in range(count):
                step = np.exp2(np.frexp(np.max(abs(row), axis=-1, keepdims=True))[1] - 2.)
                part = np.clip(np.rint(row / step), -3, 3) * step
                parts.append(part)
                row = row - part
            return np.stack(parts, axis=2).reshape(cout, -1, 128)
        values = np.concatenate((split(rows[:, :1], 9), split(rows[:, 1:], 9)), axis=1)
        if stride == 2 and 16 <= width <= 32 and ow <= 16:
            ip = 128 // width
            digits = values[:, 9:].reshape(cout, kh, 9, 128)[:, :, :5, :16 * kw:16]
            dots = np.zeros((cout, kh, ip, ow, 5, 128))
            for slot in range(ip):
                for x in range(ow):
                    for tap in range(kw):
                        sx = x * stride + tap - pad
                        if 0 <= sx < width:
                            dots[:, :, slot, x, :, slot * width + sx] = digits[..., tap]
            values = np.concatenate((values[:, :9], dots.reshape(cout, -1, 128)), axis=1)
    elif fast or wide or (vector and ow == 128 and cin == groups == cout):
        tap_values = values[:, 1:, :2].reshape(cout, -1, 128)
        if paired_tile:
            odd = np.zeros_like(tap_values)
            odd[..., 1::2] = tap_values[..., ::2]
            if pad:
                odd[:, 0::6, 1] = 0
                odd[:, 1::6, 1] = 0
            shared = np.zeros_like(tap_values[:, :8])
            shared[:, :6] = odd[:, :6]
            shared[:, 2:] += tap_values[:, 12:]
            tap_values = np.concatenate((tap_values[:, :12], shared, odd[:, 6:]), axis=1)
        bias_values = rows[:, :1] if paired_tile else values[:, :1].reshape(cout, 3, 128)
        values = np.concatenate((bias_values, tap_values), axis=1)
    values = values.reshape(-1, 128)
    packed_dw = packed and cin == groups == cout
    bin_scale = 2 if packed_dw else 0.5 if packed else stride
    clamp = -7.875 * bin_scale if params.get('act_out0') == 'silu' else -3.75
    samples = 128
    if packed and not packed_dw and width in (16, 32) and ow == width and kh == kw == 3 and stride == pad == 1 and params['in0_d2'] % (128 // width) == 0 and params.get('act_out0') == 'silu':
        clamp = -7.875
    sweep_samples = 4 if paired_tile else 8 if fast or (vector and cin == groups == cout and ow == 128) else 32
    if packed_dw:
        sweep_samples = 128 if stride == 2 and 16 <= width <= 32 and ow <= 16 else 256
    controls = np.broadcast_to(np.array([0, clamp, -1 / 64, 1 / (32 * samples), 1 / samples] if packed and not packed_dw else
                                         [0, clamp, -bin_scale / 32 if packed_dw and stride == 2 and width <= 32 else -(sweep_samples - 1) / (32 * sweep_samples) * bin_scale,
                                          bin_scale / (16 * sweep_samples), 1 / sweep_samples])[:, None], (5, 128)).copy()
    if packed_dw:
        controls[1, :] = -4 if stride == 2 and params.get('act_out0') == 'hardswish' else -3.9375 if params.get('act_out0') == 'silu' else clamp
        controls[2:, :] = np.array([-stride / 64, stride / (32 * sweep_samples), 1 / sweep_samples])[:, None]
    return {'weights': np.concatenate([controls, values])}


def _outer_fold(module, **params):
    import numpy as np

    fused = not hasattr(module, 'weight')
    w = (module.op0_weight if fused else module.weight).double()
    if w.ndim == 3:
        w = w.unsqueeze(2)
    cout, ni, kh, kw = w.shape
    cin, groups = params['cin'], params['groups']
    bias = getattr(module, 'op0_bias' if fused else 'bias', None)
    bias = w.new_zeros(cout) if bias is None else bias.double()
    if fused:
        scale = module.op1_weight.double() / (module.op1_running_var.double() + 1e-5).sqrt()
        w = w * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale

    if cin == groups == cout:
        taps = w[:, 0].reshape(cout, kh * kw).T.numpy()
    else:
        taps = np.zeros((kh, kw, cin, cout))
        co = cout // groups
        for g in range(groups):
            taps[:, :, g*ni:(g+1)*ni, g*co:(g+1)*co] = w[g*co:(g+1)*co].permute(2, 3, 1, 0).numpy()
        taps = taps.reshape(-1, cout)
    blocks = (cout + 127) // 128
    rows = np.concatenate((bias.numpy()[None], taps))
    rows = np.pad(rows, ((0, 0), (0, blocks * 128 - cout)))
    rows = rows.reshape(-1, blocks, 128).transpose(1, 0, 2)
    digits = []
    for _ in range(3):
        step = np.exp2(np.frexp(np.max(np.abs(rows), axis=-1, keepdims=True))[1] - 5.)
        digit = np.clip(np.rint(rows / step), -31, 31) * step
        digits.append(digit)
        rows = rows - digit
    values = np.stack(digits, axis=2).reshape(-1, 128)
    clamp = {'silu': -7.875, 'hardswish': -4., 'gelu': -5.}.get(params.get('act_out0'), -7.875)
    stream = (cin == groups == cout and kh == kw == 3 and params['stride'] == 1
              and params['padding'] <= 1 and all(
                  params[f'in0_d{d}'] == params[f'out0_d{d}'] + 2 - 2 * params['padding']
                  for d in (2, 3)))
    samples = 2 if stream else (8 if cin == groups == cout else 16) if params['in0_d3'] > 7 else 32
    # Compensate for upward rounding in the two-sample LUT average.
    center = -(samples - 1) / (32 * samples) - (1 / 128 if stream else 0)
    controls = np.broadcast_to(np.array([clamp, center, 1 / (16 * samples), 1 / samples])[:, None], (4, 128))
    return {'weights': np.concatenate((controls, values))}


def _channel_fold(module, **params):
    """Build bias and tap rows in the order consumed by the channel dots."""
    import numpy as np

    w = module.weight.detach().double().numpy()
    if w.ndim == 3:
        w = w[:, :, None, :]
    cout, ci, kh, kw = w.shape
    cin, groups = params['cin'], params['groups']
    co = cout // groups
    phased = cin % 16 != 0
    blocks = (cin + (15 if phased else 0) + 127) // 128
    taps = np.zeros((cout, kh, kw, blocks * 128))
    for g in range(groups):
        sl = slice(g * co, (g + 1) * co)
        taps[sl, :, :, g * ci:(g + 1) * ci] = w[sl].transpose(0, 2, 3, 1)
    if phased:
        # The cyclic window starts on a 16-lane boundary. Fold the
        # pixel's remaining lane offset into its coefficient rows.
        aligned = np.zeros((cout, kh, kw, 16, blocks * 128))
        for phase in range(16):
            prefix = (phase * cin) % 16
            aligned[:, :, :, phase, prefix:prefix + cin] = taps[..., :cin]
        taps = aligned
    taps = taps.reshape(cout, -1, 128)
    # Retain a residual against the first row's quantization grid.
    step = np.exp2(np.frexp(np.max(np.abs(taps), axis=-1, keepdims=True))[1] - 7.)
    high = np.clip(np.rint(taps / step), -127, 127) * step
    parts = np.stack((high, taps - high), axis=2).reshape(cout, -1, 128)
    bias = getattr(module, 'bias', None)
    b = np.zeros(cout) if bias is None else bias.detach().double().numpy()
    b = np.broadcast_to(b[:, None, None], (cout, 1, 128))
    clamp = {'silu': -7.875, 'hardswish': -4., 'gelu': -10.}[params['act_out0']]
    samples = 16
    controls = [clamp, -(samples - 1) / (16 * samples), 1 / (8 * samples), 1 / samples]
    return {'weights': np.concatenate((np.broadcast_to(np.array(controls)[:, None], (4, 128)),
                                       np.concatenate((b, parts), axis=1).reshape(-1, 128)))}


def fold(module, **params):
    import numpy as np

    fused = not hasattr(module, 'weight')
    w = (module.op0_weight if fused else module.weight).detach().double()
    if w.ndim == 3:
        w = w.unsqueeze(2)
    cout, ci, kh, kw = w.shape
    b = getattr(module, 'op0_bias' if fused else 'bias', None)
    b = w.new_zeros(cout) if b is None else b.detach().double()
    if fused:
        scale = module.op1_weight.double() / (module.op1_running_var.double() + 1e-5).sqrt()
        w = w * scale[:, None, None, None]
        b = module.op1_bias.double() + (b - module.op1_running_mean.double()) * scale

    blocks = (ci + 15) // 16
    taps = np.pad(w.permute(0, 1, 3, 2).numpy(), ((0, 0), (0, blocks * 16 - ci), (0, 0), (0, 0)))
    taps = taps.reshape(cout, blocks, 16, kw, kh).transpose(0, 1, 3, 2, 4).reshape(cout, blocks, kw, 16 * kh)
    rows = np.zeros((cout, 1 + blocks * kw * 3, 128))
    rows[:, 0, 0] = b.numpy()
    dst = rows[:, 1:].reshape(cout, blocks, kw, 3, 128)
    # Each coefficient row shares a scale. Split into radix digits on
    # a common grid before quantizing the row.
    step = np.exp2(np.frexp(abs(taps).max(axis=-1, keepdims=True))[1] - 4.)
    for i in range(3):
        part = np.clip(np.rint(taps / step), -15, 15) * step
        dst[..., i, :16 * kh] = part
        taps = taps - part
        step /= 16
    controls = np.zeros((5, 128))
    clamp = {'silu': -15.75, 'hardswish': -4., 'gelu': -15.75}[params['act_out0']]
    controls[1:, 0] = (clamp, -63 / 1024, 1 / 512, 1 / 64)
    ih, oh, stride = params['in0_d2'], params['out0_d2'], params['stride']
    masks = np.ones((4, 128))
    for flags in range(4):
        for slot in range(kh + 1):
            d = slot - 1 - params['padding']
            end = min(128, oh * stride)
            if slot and flags & 1:
                end = min(end, (ih - 1) % 128 + 1 - d)
            start = max(0, -d) if slot and flags & 2 else 0
            bits = sum(1 << lane for lane in range(0, end, stride) if lane >= start)
            for byte in range(16):
                code = (bits >> (8 * byte)) & 255
                masks[flags, slot * 16 + byte] = (-1 if code & 128 else 1) * ((code & 63) / 64 + (0 if code & 64 else 1))
    return {'weights': np.concatenate((controls, rows.reshape(-1, 128))), 'masks': masks}
