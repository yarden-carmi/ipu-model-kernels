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
    r0 = aten.conv2d.default(_v(ins[0], [1, 3, 256, 256], [196608, 65536, 256, 1], 0), module.op0_weight, None, [2, 2], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 16, 128, 128], [262144, 16384, 128, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.silu_.default(_v(op1, [1, 16, 128, 128], [262144, 16384, 128, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 16, 128, 128])}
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
    packed = width <= 64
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
    if wide:
        values = np.concatenate((values[:, :1].reshape(cout, 3, 128),
                                 values[:, 1:, :2].reshape(cout, -1, 128)), axis=1)
    values = values.reshape(-1, 128)
    packed_dw = packed and cin == groups == cout
    bin_scale = 2 if packed_dw else 0.5 if packed else stride
    clamp = -7.875 * bin_scale if params.get('act_out0') == 'silu' else -3.75
    samples = 4096 if width <= 7 else 2048
    sweep_samples = 8 if fast else 16 if vector and cin == groups == cout and ow == 128 else 32
    if packed_dw and stride == 2:
        sweep_samples = 2048 if width <= 32 else 256
    controls = np.broadcast_to(np.array([0, clamp, -1 / 64, 1 / (32 * samples), 1 / samples] if packed and not packed_dw else
                                         [0, clamp, -bin_scale / 32 if packed_dw and stride == 2 and width <= 32 else -(sweep_samples - 1) / (32 * sweep_samples) * bin_scale,
                                          bin_scale / (16 * sweep_samples), 1 / sweep_samples])[:, None], (5, 128)).copy()
    if packed_dw and stride == 2 and width <= 32:
        curve = np.array([-1, -1 / 32, -1 / 16, 3 / 64, 3 / 32])
        controls = np.concatenate((controls, np.broadcast_to(curve[:, None], (5, 128))))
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
    controls = np.broadcast_to(np.array([clamp, -31 / 1024, 1 / 512, 1 / 32])[:, None], (4, 128))
    return {'weights': np.concatenate((controls, values))}


def fold(module, **params):
    import numpy as np
    fused = not hasattr(module, 'weight')
    w = (module.op0_weight if fused else module.weight).double()
    if w.ndim == 3:
        w = w.unsqueeze(2)
    cout, ni, kh, kw = w.shape
    bias = getattr(module, 'op0_bias' if fused else 'bias', None)
    bias = w.new_zeros(cout) if bias is None else bias.double()
    if fused:
        scale = module.op1_weight.double() / (module.op1_running_var.double() + 1e-5).sqrt()
        w = w * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    stride, pad, ow = (params[k] for k in ('stride', 'padding', 'out0_d3'))
    width = params['in0_d3']
    pitch = (width + 127) // 128
    vector = stride == 1 and ow <= 128 and ow % 64 == 0 and kw - pad <= 4
    tile = pad == 0 and pitch == 3 and kw <= 3 and 2 * ow <= width
    wide = stride == 2 and 64 < ow <= 128 and (tile or (pitch == 2 and kw <= 4))
    spatial = wide and kw <= 3 and 2 * ow <= width
    compact = stride == 1 and ow < 64 and pitch == 1 and kw - pad <= 4
    silu = params.get('act_out0') == 'silu'
    mask = np.full((1, 128), -63 / 64)

    def digit(row, bits=5):
        step = np.exp2(np.frexp(np.max(np.abs(row), axis=-1, keepdims=True))[1] - 1 - bits)
        bound = 2 ** (bits + 1) - 1
        return np.clip(np.rint(row / step), -bound, bound) * step

    if compact:
        for x in range(kw):
            for byte in range(16):
                bits = sum(1 << bit for bit in range(8)
                           if 0 <= 8 * byte + bit + x - pad < width and 8 * byte + bit < ow)
                mask[0, 16 * (x + 1) + byte] = (1 + bits / 64 if bits < 64 else
                    (bits - 64) / 64 if bits < 128 else
                    -(1 + (bits - 128) / 64) if bits < 192 else -(bits - 192) / 64)
        mask[0, -1] = 1
        per_row = 128 // (kh * kw)
        blocks = (ni + per_row - 1) // per_row
        coeff = np.zeros((cout, blocks, 128))
        padded = np.pad(w.numpy(), ((0, 0), (0, blocks * per_row - ni), (0, 0), (0, 0)))
        coeff[:, :, :per_row * kh * kw] = padded.reshape(cout, blocks, -1)
        b = bias.numpy()[:, None]
        bd = []
        for _ in range(3):
            v = digit(b)
            bd.append(v)
            b = b - v
        bias_rows = np.broadcast_to(np.stack(bd, axis=1), (cout, 3, 128)).copy()
        clamp = -15.75 if silu else -3.75
        controls = np.broadcast_to(np.array([0, clamp, -63 / 1024, 1 / 512, 1 / 64] if cout > 120 else
                                            [0, clamp, -31 / 512, 1 / 256, 1 / 32])[:, None], (5, 128)).copy()
        if cout > 120 and ow <= 8:
            bias_rows[:, :, -1] = 0
            bias_rows[:, 0, -1] = 1 / 16
            controls[2:4, -1] = 0
        hi = digit(coeff)
        coeff_rows = np.stack((hi, coeff - hi), axis=2).reshape(cout, 2 * blocks, 128)
        return {'weights': np.concatenate((controls, np.concatenate((bias_rows, coeff_rows), axis=1).reshape(-1, 128))), 'mask': mask}

    phases = kw if spatial else (128 // ow) * kw if vector else 16
    rows = np.zeros((cout, 1 + ni * kh * phases, 128))
    rows[:, 0] = bias.numpy()[:, None]
    taps = rows[:, 1:].reshape(cout, ni, kh, phases, 128)
    if spatial:
        taps[..., ::2] = w.numpy()[..., None]
    elif vector:
        for slot in range(128 // ow):
            taps[:, :, :, slot * kw:(slot + 1) * kw, slot * ow:(slot + 1) * ow] = w.numpy()[..., None]
    else:
        for phase in range(16):
            taps[:, :, :, phase, phase * stride:phase * stride + kw] = w.numpy()

    def residual(row):
        if spatial:
            tap = row[:, 1:].reshape(cout, ni, kh, 1, kw * 128)
            return np.concatenate((digit(row[:, :1]), digit(tap).reshape(cout, -1, 128)), axis=1)
        return digit(row, 4 if stride == 2 and ow < 16 else 5)

    high = residual(rows)
    mid = residual(rows - high)
    low = residual(rows - high - mid)
    values = np.stack((high, mid, low), axis=2)
    if spatial:
        scalar = values[:, 1:, :2, 0].reshape(cout, ni, kh * kw, 2).transpose(0, 1, 3, 2)
        packed = np.pad(scalar, ((0, 0), (0, 0), (0, 0), (0, 128 - kh * kw))).reshape(cout, 2 * ni, 128)
        values = np.concatenate((values[:, :1].reshape(cout, 3, 128), packed), axis=1)
    elif wide:
        values = np.concatenate((values[:, :1].reshape(cout, 3, 128), values[:, 1:, :2].reshape(cout, -1, 128)), axis=1)
    clamp = -7.875 * stride if silu else -3.75
    controls = np.broadcast_to(np.array([0, clamp, (-7 / 256 if spatial else -31 / 1024) * stride,
                                        stride / (128 if spatial else 512), 1 / (8 if spatial else 32)])[:, None], (5, 128))
    return {'weights': np.concatenate((controls, values.reshape(-1, 128))), 'mask': mask}
