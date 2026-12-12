# ---- frozen reference (stage 1): do not change ----
"""The call's reference: the model's own operation, written by the harness (spec §4.9 Two stages).
Each operation is the model's own ATen call with its recorded arguments; an input is read through its
recorded view with torch.as_strided."""
import torch

def _v(t, shape, stride, offset):
    """A tensor read through its recorded view (shape, stride, offset on its storage)."""
    if not stride:
        return t.reshape(shape)
    n = 1
    for d in shape:
        n *= int(d)
    top = int(offset) + sum((int(d) - 1) * int(s) for d, s in zip(shape, stride)) if n else -1
    if top >= t.numel() and n == t.numel():
        # the view reaches past the stored tensor, which holds exactly the elements it reads (a slice of a larger
        # storage the capture copied alone: a decode step's row of the key/value cache): in the view's own order
        return t.reshape(tuple(shape))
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


def _fl(t):
    """A tensor a floating-point operation reads, as FP32 when it is boolean or integer."""
    return t if t.is_floating_point() else t.float()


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
    r0 = aten.conv2d.default(_v(ins[0], [1, 256, 60, 80], [1228800, 4800, 80, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.sigmoid.default(_v(op0, [1, 1, 60, 80], [4800, 4800, 80, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 1, 60, 80])}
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


def _channel_fold(module, **params):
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
    original = rows
    digits = []
    for _ in range(3):
        step = np.exp2(np.frexp(np.max(np.abs(rows), axis=-1, keepdims=True))[1] - 5.)
        digit = np.clip(np.rint(rows / step), -31, 31) * step
        digits.append(digit)
        rows = rows - digit
    values = np.stack(digits, axis=2).reshape(-1, 128)
    clamp = {'silu': -7.875, 'hardswish': -4., 'gelu': -5.}.get(params.get('act_out0'), -7.875)
    short_sweep = params['stride'] == 1 and params.get('act_out0') == 'hardswish'
    samples = 8 if cin == groups == cout and (params['in0_d3'] > 7 or short_sweep) else 16
    if (cin == groups == cout and short_sweep and kh == kw == 5 and params['padding'] == 2
            and 5 <= params['in0_d3'] <= 7 and params['in0_d3'] == params['out0_d3']
            and 5 <= params['in0_d2'] == params['out0_d2'] and blocks <= 5):
        samples = 4
    controls = np.broadcast_to(np.array([clamp, -(samples - 1) / (32 * samples), 1 / (16 * samples), 1 / samples])[:, None], (4, 128))
    if cin == groups == cout:
        # Each wide-format digit is exactly representable with one mantissa
        # bit. Subtract that digit, rather than a finer grid the codec rounds.
        residual = original.copy()
        wide = []
        for _ in range(7):
            exp = np.frexp(np.abs(residual))[1] - 1
            peak = np.frexp(np.max(np.abs(residual), axis=-1, keepdims=True))[1] - 1
            step = np.exp2(np.maximum(exp - 1, peak - 15).astype(float))
            digit = np.rint(residual / step) * step
            # Carry to the next binade is valid, but can change the row scale.
            # Round again against the digit's actual scale for e4 subnormals.
            peak = np.frexp(np.max(np.abs(digit), axis=-1, keepdims=True))[1] - 1
            substep = np.exp2(peak.astype(float) - 17)
            digit = np.rint(digit / substep) * substep
            wide.append(digit)
            residual -= digit
        values = np.concatenate((values, np.stack(wide, axis=2).reshape(-1, 128)))
    return {'weights': np.concatenate((controls, values))}


def _seed_fold(module, **params):
    import numpy as np

    fused = not hasattr(module, 'weight')
    weight = (module.op0_weight if fused else module.weight).double()
    if weight.ndim == 3:
        weight = weight.unsqueeze(2)
    cout, ci, kh, kw = weight.shape
    bias = getattr(module, 'op0_bias' if fused else 'bias', None)
    bias = weight.new_zeros(cout) if bias is None else bias.double()
    if fused:
        scale = module.op1_weight.double() / (module.op1_running_var.double() + 1e-5).sqrt()
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale

    iw, ow = params['in0_d3'], params['out0_d3']
    if params.get('act_out0') in ('sigmoid', 'tanh'):
        factor = 0.5 if params['act_out0'] == 'sigmoid' else 1.0
        weight = weight * factor
        bias = bias * factor + 3
    stride, pad = params['stride'], params['padding']
    ip = 1 if iw < 14 else max(1, 128 // iw)
    op = 1 if ow < 14 else max(1, 128 // ow)
    pitch = (ip * iw + 127) // 128
    if (params['cin'] == params['groups'] == cout and kh == kw == 3 and pad == 1
            and iw == ow * stride == 128 and params['in0_d2'] == stride * params['out0_d2']
            and params['out0_d2'] % op == 0):
        scalar = np.concatenate((bias.numpy()[:, None], weight.numpy().reshape(cout, 9)), axis=1)
        rows = np.broadcast_to(scalar[..., None], (cout, 10, 128)).copy()
        if stride == 2:
            rows[..., 1::2] = 0
        parts = []
        for _ in range(2):
            step = np.exp2(np.frexp(np.max(abs(rows), axis=-1, keepdims=True))[1] - 6)
            digit = np.clip(np.rint(rows / step), -63, 63) * step
            parts.append(digit)
            rows -= digit
        s = 4 if stride == 2 else 8
        controls = np.broadcast_to(np.array([-7.875*stride, -(s-1)*stride/(32*s), 1/s, stride/(16*s), 0, 0, 0, 0])[:, None], (8, 128))
        return {'weights': np.concatenate((controls, np.stack(parts, axis=2).reshape(-1, 128)))}
    vector = op == 1 and kw - pad <= 4 and (
        (stride == 2 and pitch == 2 and ow <= 128)
        or (stride == 1 and ip == 1 and pitch == 1))
    center = (stride == 1 and ip > 1 and params['cin'] == params['groups'] == cout
              and iw == ow and params['in0_d2'] == params['out0_d2']
              and pad < kh and kw - pad <= 4)
    lanes = [0, 1, 2, 3, 13][:kw]
    rows = np.zeros((cout, 1 + ci * kh * (kw if vector else 1), 128))
    rows[:, 0] = bias.numpy()[:, None]
    if vector:
        rows[:, 1:] = weight.numpy().reshape(cout, -1, 1)
        if stride == 2:
            rows[..., 1::2] = 0
        else:
            rows[..., ow:] = 0
    else:
        rows[:, 1:, lanes] = weight.numpy().reshape(cout, ci * kh, kw)
    digits = []
    for _ in range(8):
        exp = np.frexp(np.abs(rows))[1] - 1
        peak = np.frexp(np.max(np.abs(rows), axis=-1, keepdims=True))[1] - 1
        step = np.exp2(np.maximum(exp - 1, peak - 6).astype(float))
        digit = np.rint(rows / step) * step
        actual_peak = np.frexp(np.max(np.abs(digit), axis=-1, keepdims=True))[1] - 1
        grid = np.exp2(actual_peak.astype(float) - 6)
        digit = np.rint(digit / grid) * grid
        digits.append(digit)
        rows -= digit

    samples = (8 if stride == 2 else 16) if vector else 64
    clamp = -6.0 if params.get('act_out0') == 'sigmoid' else -3.0 if params.get('act_out0') == 'tanh' else -7.875
    controls = np.broadcast_to(np.array([clamp, -1 / 32, 1 / (32 * samples),
                                         1 / (16 * samples), 1 / samples])[:, None], (5, 128))
    if vector and stride == 1 and iw >= 16:
        block = 128 // (kh * kw)
        blocks = (ci + block - 1) // block
        packed = np.zeros((cout, blocks * block, kh * kw))
        packed[:, :ci] = weight.numpy().reshape(cout, ci, kh * kw)
        residual = np.zeros((cout, blocks, 128))
        residual[..., :block * kh * kw] = packed.reshape(cout, blocks, -1)
        parts = []
        for _ in range(5):
            step = np.exp2(np.frexp(np.max(np.abs(residual), axis=-1, keepdims=True))[1] - 5.)
            part = np.clip(np.rint(residual / step), -31, 31) * step
            parts.append(part)
            residual -= part
        bias_rows = np.stack(digits, axis=2)[:, 0]
        taps = np.stack(parts, axis=2).reshape(cout, -1, 128)
        return {'weights': np.concatenate((controls, np.zeros((3, 128)),
                                           np.concatenate((bias_rows, taps), axis=1).reshape(-1, 128)))}
    values = np.stack(digits, axis=2).reshape(cout, -1, 128)
    if center:
        middle = np.zeros((cout, kw, 4, 128))
        for x, lane in enumerate(lanes):
            dx = x - pad
            for s in range(ip):
                lo, hi = s * iw + max(0, -dx), s * iw + min(iw, iw - dx)
                middle[:, x, :, lo:hi] = values[:, 8*(pad+1):8*(pad+1)+4, lane, None]
        values = np.concatenate((values[:, :8], middle.reshape(cout, -1, 128), values[:, 8:]), axis=1)
    return {'weights': np.concatenate((controls, np.zeros((3, 128)), values.reshape(-1, 128)))}


def _outer_fold(module, **params):
    import math
    import numpy as np

    fused = not hasattr(module, 'weight')
    weight = (module.op0_weight if fused else module.weight).double()
    if weight.ndim == 3:
        weight = weight.unsqueeze(2)
    cout, ci, kh, kw = weight.shape
    bias = getattr(module, 'op0_bias' if fused else 'bias', None)
    bias = weight.new_zeros(cout) if bias is None else bias.double()
    if fused:
        scale = module.op1_weight.double() / (module.op1_running_var.double() + 1e-5).sqrt()
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    weight = weight.numpy()

    ih, oh, ow = params['in0_d2'], params['out0_d2'], params['out0_d3']
    stride, pad = params['stride'], params['padding']
    ip = max(1, 128 // ih)
    phases = min(ow, ip // math.gcd(ip, stride))
    nb = 1 + (ip + kw - 2) // ip
    nz = 2 if ih > 128 and kh > 1 else 1
    pitch = 4 + phases * ci * nb * nz * 4
    values = np.zeros((8 + cout * oh * pitch, 128), dtype=np.float32)
    rows = values[8:].reshape(cout, oh, pitch, 128)
    clamp = {'silu': -7.875, 'hardswish': -4., 'gelu': -5.}.get(params.get('act_out0'), -7.875)
    samples = 64 if ih < 14 else 16
    values[:5] = np.array([clamp, -1/32, 1/(32*samples), 1/(16*samples), 1/samples])[:, None]

    def digits(residual):
        for _ in range(4):
            exp = np.frexp(np.abs(residual))[1] - 1
            peak = np.frexp(np.max(np.abs(residual), axis=-1, keepdims=True))[1] - 1
            step = np.exp2(np.maximum(exp - 1, peak - 6).astype(float))
            digit = np.rint(residual / step) * step
            grid = np.exp2(np.frexp(np.max(np.abs(digit), axis=-1, keepdims=True))[1].astype(float) - 7)
            digit = np.rint(digit / grid) * grid
            yield digit
            residual = residual - digit

    for d, part in enumerate(digits(bias.numpy()[:, None])):
        rows[:, :, d] = part[:, None]
    taps = rows[:, :, 4:].reshape(cout, oh, phases, ci, nb, nz, 4, 128)
    for y in range(oh):
        top = y * stride - pad
        z0 = max(0, top) // 128
        for phase in range(phases):
            x0 = (phase * stride - pad) % ip
            tile = np.zeros((cout, ci, nb, nz, 128))
            for ky in range(kh):
                iy = top + ky
                if 0 <= iy < ih:
                    for kx in range(kw):
                        b, s = divmod(x0 + kx, ip)
                        tile[:, :, b, iy // 128 - z0, s * ih + iy % 128] = weight[:, :, ky, kx]
            for d, part in enumerate(digits(tile)):
                taps[:, y, phase, :, :, :, d] = part
    return {'weights': values}


def fold(module, **params):
    return _seed_fold(module, **params)
