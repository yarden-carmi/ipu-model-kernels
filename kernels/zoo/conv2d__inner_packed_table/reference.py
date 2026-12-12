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
    r0 = aten.conv2d.default(_v(ins[0], [1, 120, 14, 14], [23520, 196, 14, 1], 0), module.op0_weight, None, [1, 1], [2, 2], [1, 1], 120)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 120, 14, 14], [23520, 196, 14, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.hardswish_.default(_v(op1, [1, 120, 14, 14], [23520, 196, 14, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 120, 14, 14])}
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
    original = rows
    digits = []
    for _ in range(3):
        step = np.exp2(np.frexp(np.max(np.abs(rows), axis=-1, keepdims=True))[1] - 5.)
        digit = np.clip(np.rint(rows / step), -31, 31) * step
        digits.append(digit)
        rows = rows - digit
    values = np.stack(digits, axis=2).reshape(-1, 128)
    clamp = {'silu': -7.875, 'hardswish': -4., 'gelu': -5.}.get(params.get('act_out0'), -7.875)
    samples = 8 if cin == groups == cout and params['in0_d3'] > 7 else 16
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
        quick = np.broadcast_to(np.array([-1 / 64, 1 / 32, 1 / 2])[:, None], (3, 128))
        values = np.concatenate((values, quick))
    return {'weights': np.concatenate((controls, values))}


def fold(module, **params):
    import numpy as np

    fused = not hasattr(module, 'weight')
    w = (module.op0_weight if fused else module.weight).double()
    if w.ndim == 3:
        w = w.unsqueeze(2)
    cout, ci, kh, kw = w.shape
    bias = getattr(module, 'op0_bias' if fused else 'bias', None)
    bias = w.new_zeros(cout) if bias is None else bias.double()
    if fused:
        scale = module.op1_weight.double() / (module.op1_running_var.double() + 1e-5).sqrt()
        w *= scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale

    iw, ow = params['in0_d3'], params['out0_d3']
    ih, oh = params['in0_d2'], params['out0_d2']
    stride, pad = params['stride'], params['padding']
    ip = 9 if iw == 14 else 1
    op = 14 if ow == 14 else 1
    pitch = (ip * iw + 127) // 128
    spatial = (params['cin'] == params['groups'] == cout and kh == kw == 3 and pad == 1
               and iw == ow * stride == 128 and ih == stride * oh and oh % op == 0)
    wide = stride == 2 and pitch == 2 and ow <= 128 and op == 1 and kw - pad <= 4
    vector = wide or (stride == ip == op == pitch == 1 and kw - pad <= 4)
    center = (stride == 1 and iw == ow == 14 and ih == oh <= op
              and params['cin'] == params['groups'] == cout and pad < kh and kw - pad <= 4)
    samples = (4 if stride == 2 else 8) if spatial else 8 if wide else 16 if vector and params['act_out0'] != 'hardswish' else 256
    clamp = -7.875 if params['act_out0'] == 'silu' else -3.75
    controls = ([clamp*stride, -(samples-1)*stride/(32*samples), 1/samples, stride/(16*samples)]
                if spatial else [clamp, -1/32, 1/(32*samples), 1/(16*samples), 1/samples])
    if wide and params['act_out0'] == 'hardswish':
        # The wide path uses the same LUT bin width as the unit-stride path.
        controls[1] = -(samples + 1) / (32 * samples)
        controls[2] = 1 / (32 * samples)
    if not spatial and ow <= 14:
        controls[1] /= 2
        controls[2] /= 2
        controls[3] /= 2
        controls[0] = max(controls[0], -3.75)
    header = np.zeros((8, 128))
    header[:len(controls)] = np.array(controls)[:, None]

    def split(rows, count, bits=None):
        rows = rows.copy()
        parts = []
        for _ in range(count):
            peak = np.frexp(np.max(abs(rows), axis=-1, keepdims=True))[1] - 1
            exp = np.frexp(abs(rows))[1] - 1
            grid = np.exp2((peak - bits if bits is not None else np.maximum(exp - 1, peak - 15)).astype(float))
            part = np.rint(rows / grid) * grid
            if bits is not None:
                part = np.clip(part, -(2**(bits+1)-1)*grid, (2**(bits+1)-1)*grid)
            else:
                actual = np.frexp(np.max(abs(part), axis=-1, keepdims=True))[1] - 1
                grid = np.exp2(actual.astype(float) - 17)
                part = np.rint(part / grid) * grid
            parts.append(part)
            rows -= part
        return np.stack(parts, axis=2)

    if spatial:
        scalar = np.concatenate((bias.numpy()[:, None], w.numpy().reshape(cout, 9)), axis=1)
        rows = np.broadcast_to(scalar[..., None], (cout, 10, 128)).copy()
        if stride == 2:
            rows[..., 1::2] = 0
        values = split(rows, 2, 5)
    else:
        lanes = [0, 1, 2, 3, 13][:kw]
        rows = np.zeros((cout, 1 + ci * kh * (kw if vector else 1), 128))
        rows[:, 0] = bias.numpy()[:, None]
        if vector:
            rows[:, 1:] = w.numpy().reshape(cout, -1, 1)
            if wide:
                rows[..., 1::2] = 0
            else:
                rows[..., ow:] = 0
        else:
            rows[:, 1:, lanes] = w.numpy().reshape(cout, ci * kh, kw)
        parts = split(rows, 8, 4 if stride == 2 and ip > 1 and op == 1 else None)
        values = parts.reshape(cout, -1, 128)
        if False:
            block = 128 // (kh * kw)
            packed = np.zeros((cout, (ci + block - 1)//block, 128))
            for c in range(ci):
                start = c % block * kh * kw
                packed[:, c//block, start:start+kh*kw] = w[:, c].numpy().reshape(cout, -1)
            values = np.concatenate((parts[:, 0], split(packed, 5, 4).reshape(cout, -1, 128)), axis=1)
        elif center:
            middle = np.zeros((cout, kw, 4, 128))
            for x, lane in enumerate(lanes):
                dx = x - pad
                for s in range(ip):
                    lo, hi = s*iw + max(0, -dx), s*iw + min(iw, iw-dx)
                    middle[:, x, :, lo:hi] = parts[:, 1+pad, :4, lane, None]
            values = np.concatenate((values[:, :8], middle.reshape(cout, -1, 128), values[:, 8:]), axis=1)
    return {'weights': np.concatenate((header, values.reshape(-1, 128)))}
