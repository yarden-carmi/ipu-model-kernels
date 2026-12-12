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
    r0 = aten.conv2d.default(_v(ins[0], [1, 128, 128, 128], [2097152, 16384, 128, 1], 0), module.op0_weight, None, [2, 2], [1, 1], [1, 1], 128)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 128, 64, 64], [524288, 4096, 64, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.silu_.default(_v(op1, [1, 128, 64, 64], [524288, 4096, 64, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 128, 64, 64])}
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
    dw = groups == cin == cout
    if dw:
        taps = w[:, 0].flatten(1).T
    else:
        if groups != 1:
            expanded = w.new_zeros(cout, cin, kh, kw)
            no = cout // groups
            for g in range(groups):
                expanded[g*no:(g+1)*no, g*ni:(g+1)*ni] = w[g*no:(g+1)*no]
            w = expanded
        taps = w.permute(2, 3, 1, 0).reshape(-1, cout)
    chunks = (cout + 127) // 128
    rows = torch.cat((bias[None], taps)).numpy()
    rows = np.pad(rows, ((0, 0), (0, chunks*128 - cout)))
    rows = rows.reshape(-1, chunks, 128).transpose(1, 0, 2)
    peak_exp = np.frexp(np.max(np.abs(rows), axis=-1, keepdims=True))[1] - 1
    element_exp = np.frexp(np.abs(rows))[1] - 1
    step = np.exp2(np.maximum(element_exp, peak_exp - 6) - 4.)
    hi = np.sign(rows) * np.minimum(np.floor(np.abs(rows) / step + 0.5) * step,
                                     np.exp2(peak_exp) * (31. / 16.))
    if dw:
        width, padding, stride = (params[k] for k in ('w', 'padding', 'stride'))
        clipped = width >= kw and min(kh, kw) > padding and width * chunks <= 255
        wide = (stride == 2 and width > 16) or (stride == 1 and width > 7 and cin % 128 >= 64)
        digits = (3 if width <= 7 else 7 if wide else 2) if clipped else 2
        if digits == 2:
            values = np.stack((hi, rows-hi), axis=2).reshape(-1, 128)
        else:
            residual = rows.copy()
            parts = []
            for _ in range(digits):
                peak = np.frexp(np.max(np.abs(residual), axis=-1, keepdims=True))[1] - 1
                if digits == 3:
                    grid = np.exp2(peak - 4.)
                    digit = np.clip(np.rint(residual / grid), -31, 31) * grid
                else:
                    exp = np.frexp(np.abs(residual))[1] - 1
                    grid = np.exp2(np.maximum(exp - 1, peak - 6).astype(float))
                    digit = np.rint(residual / grid) * grid
                    peak = np.frexp(np.max(np.abs(digit), axis=-1, keepdims=True))[1] - 1
                    substep = np.exp2(peak.astype(float) - 17)
                    digit = np.rint(digit / substep) * substep
                parts.append(digit)
                residual -= digit
            if digits == 7:
                values = np.stack(parts, axis=2).reshape(-1, 128)
            else:
                taps = np.stack(parts, axis=2)[:, 1:].reshape(chunks, -1, 128)
                bias = np.stack((hi[:, 0], (rows-hi)[:, 0]), axis=1)
                values = np.concatenate((bias, taps), axis=1).reshape(-1, 128)
    else:
        taps = rows[:, 1:]
        if params['stride'] == 2 and params['h'] > 1 and cin <= 32:
            grid = np.exp2(peak_exp - 6.)
            hi = np.clip(np.rint(rows / grid), -127, 127) * grid
            taps = np.stack((hi[:, 1:], taps-hi[:, 1:]), axis=2).reshape(chunks, -1, 128)
        values = np.concatenate((hi[:, :1], rows[:, :1]-hi[:, :1], taps), axis=1).reshape(-1, 128)
    extra = []
    direct_tail = (kh == kw == 3 and params['stride'] == 1
                   and params['padding'] == 1 and params['w'] >= 3 and 0 < cout % 128 <= 32)
    if not dw and direct_tail:
        tail = w[-(cout % 128):].permute(2, 3, 1, 0).numpy()
        tail = np.pad(tail, ((0, 0), (0, 0), (0, (-cin) % 128), (0, 0)))
        extra = [tail.reshape(kh, kw, -1, 128, cout % 128).transpose(0, 1, 2, 4, 3).reshape(-1, 128)]
    else:
        extra = [np.zeros(((cout % 128) * kh * kw * ((cin + 127) // 128), 128))]
    if not dw and params['stride'] == 2 and params['h'] > 1 and cin <= 32:
        extra.insert(0, np.broadcast_to(np.array([-7/512, 1/256, 1/8])[:, None], (3, 128)))
    return {'weights': np.concatenate([np.full((1, 128), -3.75), values] + extra)}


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
        w = w * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale

    iw, ow = params['in0_d3'], params['out0_d3']
    ih, oh = params['in0_d2'], params['out0_d2']
    stride, pad = params['stride'], params['padding']
    ip = 1 if iw < 14 else max(1, 128 // iw)
    op = 1 if ow < 14 else max(1, 128 // ow)
    pitch = (ip * iw + 127) // 128
    if (params['cin'] == params['groups'] == cout and kh == kw == 3 and pad == 1
            and iw == ow * stride == 128 and ih == stride * oh and oh % op == 0):
        scalar = np.concatenate((bias.numpy()[:, None], w.numpy().reshape(cout, 9)), axis=1)
        rows = np.broadcast_to(scalar[..., None], (cout, 10, 128)).copy()
        if stride == 2:
            rows[..., 1::2] = 0
        parts = []
        bits = 5 if stride == 2 else 6
        for _ in range(1 + stride):
            step = np.exp2(np.frexp(np.max(abs(rows), axis=-1, keepdims=True))[1] - bits)
            digit = np.clip(np.rint(rows / step), 1-2**bits, 2**bits-1) * step
            parts.append(digit)
            rows -= digit
        s = 16 if stride == 2 else 8
        controls = np.broadcast_to(np.array([-7.875*stride, -(s-1)*stride/(32*s), 1/s, stride/(16*s), 0, 0, 0, 0])[:, None], (8, 128))
        return {'weights': np.concatenate((controls, np.stack(parts, axis=2).reshape(-1, 128)))}
    wide = stride == 2 and pitch == 2 and ow <= 128 and op == 1 and kw - pad <= 4
    vector = wide or (stride == ip == op == pitch == 1 and kw - pad <= 4)
    center = (stride == 1 and ip > 1 and params['cin'] == params['groups'] == cout
              and iw == ow and ih == oh and pad < kh and kw - pad <= 4)
    lanes = [0, 1, 2, 3, 13][:kw]
    samples = 8 if wide else 16 if vector else 64
    controls = np.broadcast_to(np.array([-7.875, -1/32, 1/(32*samples),
                                         1/(16*samples), 1/samples])[:, None], (5, 128))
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
    digits = []
    for _ in range(8):
        exp = np.frexp(np.abs(rows))[1] - 1
        peak = np.frexp(np.max(np.abs(rows), axis=-1, keepdims=True))[1] - 1
        grid = np.exp2(np.maximum(exp - 1, peak - 6).astype(float))
        digit = np.rint(rows / grid) * grid
        actual = np.frexp(np.max(np.abs(digit), axis=-1, keepdims=True))[1] - 1
        grid = np.exp2(actual.astype(float) - 6)
        digit = np.rint(digit / grid) * grid
        digits.append(digit)
        rows -= digit
    if vector and not wide and iw >= 16:
        block = 128 // (kh * kw)
        blocks = (ci + block - 1) // block
        residual = np.zeros((cout, blocks, 128))
        for k in range(ci):
            start = k % block * kh * kw
            residual[:, k // block, start:start + kh * kw] = w[:, k].numpy().reshape(cout, -1)
        parts = []
        for _ in range(5):
            step = np.exp2(np.frexp(np.max(np.abs(residual), axis=-1, keepdims=True))[1] - 5.)
            part = np.clip(np.rint(residual / step), -31, 31) * step
            parts.append(part)
            residual -= part
        values = np.concatenate((np.stack(digits, axis=2)[:, 0],
                                 np.stack(parts, axis=2).reshape(cout, -1, 128)), axis=1)
    else:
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
