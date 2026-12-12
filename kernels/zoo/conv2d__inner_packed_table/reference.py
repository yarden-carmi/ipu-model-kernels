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
    r0 = aten.conv2d.default(_v(ins[0], [1, 256, 64, 64], [1048576, 4096, 64, 1], 0), module.op0_weight, None, [2, 2], [1, 1], [1, 1], 256)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 256, 32, 32], [262144, 1024, 32, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.silu_.default(_v(op1, [1, 256, 32, 32], [262144, 1024, 32, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 256, 32, 32])}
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


def _channel_lane_fold(module, **params):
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
    if params['h'] == 7 or (not dw and groups == 1 and cin <= 3 and kh*kw <= 9 and params['padding'] == 0):
        # Use a shared dyadic grid so the high digit survives row quantization
        # before adding the separately quantized residual.
        grid = np.exp2(peak_exp - 4.)
        hi = np.clip(np.rint(rows / grid), -31, 31) * grid
    if dw:
        single = 25 if params['stride'] == 2 and params['h'] != 14 else 0 if params['h'] == 7 else 15 if params['stride'] == 2 else 15
        hi[:, 1:1+single] = rows[:, 1:1+single]
        values = np.stack((hi, rows-hi), axis=2).reshape(-1, 128)
    elif groups == 1 and cin <= 3 and kh*kw <= 9 and params['padding'] == 0:
        values = np.stack((hi, rows-hi), axis=2).reshape(-1, 128)
    else:
        values = np.concatenate((hi[:, :1], rows[:, :1]-hi[:, :1], rows[:, 1:]), axis=1).reshape(-1, 128)
    extra = []
    direct_tail = (kh == kw == 3 and params['stride'] == 1
                   and params['padding'] == 1 and params['w'] >= 3 and 0 < cout % 128 <= 32)
    if not dw and direct_tail:
        tail = w[-(cout % 128):].permute(2, 3, 1, 0).numpy()
        tail = np.pad(tail, ((0, 0), (0, 0), (0, (-cin) % 128), (0, 0)))
        extra = [tail.reshape(kh, kw, -1, 128, cout % 128).transpose(0, 1, 2, 4, 3).reshape(-1, 128)]
    elif not dw:
        extra = [np.zeros(((cout % 128) * kh * kw * ((cin + 127) // 128), 128))]
    if dw:
        # Wider exponent fields leave fewer mantissa bits per digit. Construct
        # residuals from representable digits, including the row-scale floor.
        for fe in (4, 6):
            residual = rows.copy()
            digits = []
            for _ in range(6):
                peak = np.frexp(np.max(abs(residual), axis=-1, keepdims=True))[1] - 1
                exponent = np.frexp(abs(residual))[1] - 1
                mantissa = 7 - fe
                grid = np.exp2(np.maximum(exponent, peak - (2**fe - 2)) - mantissa)
                digit = np.sign(residual) * np.floor(abs(residual) / grid) * grid
                digits.append(digit)
                residual -= digit
            extra.append(np.stack(digits, axis=2).reshape(-1, 128))
        extra.append(np.zeros((1, 128)))
    return {'weights': np.concatenate([np.full((1, 128), -3.75), values] + extra)}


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

    # Broadcast one filter's coefficients across spatial lanes at runtime.
    # Separate residual rows preserve small coefficients and differences
    # between taps without widening the multiply operands.
    def split(rows, count):
        parts = []
        for _ in range(count-1):
            grid = np.exp2(np.frexp(np.max(abs(rows), axis=-1, keepdims=True))[1] - 5.)
            digit = np.clip(np.rint(rows / grid), -31, 31) * grid
            parts.append(digit)
            rows = rows - digit
        return np.stack((*parts, rows), axis=-2)

    stride = params['stride']
    digits = 2 + (params['groups'] > 1 and stride == 1)
    b = split(np.broadcast_to(bias.numpy()[:, None], (cout, 128)), 2)
    taps = split(np.pad(w.numpy(), ((0, 0), (0, 0), (0, 0), (0, 128-kw))), digits)
    taps = taps.reshape(cout, digits*ni*kh, 128)
    clamp = {'silu': -7.875 if stride == 1 else -15., 'hardswish': -3.75, 'gelu': -5.}[params['act_out0']]
    floor = -2.**-126 if params['act_out0'] == 'hardswish' else 0.
    samples = 32 if params['act_out0'] == 'hardswish' else 16
    interval = stride / 16
    controls = np.broadcast_to(np.array([0, clamp, -(samples-1)*interval/(2*samples), interval/samples, 1/samples, 2.**-96, floor])[:, None], (7, 128))
    width, ow, pad = params['in0_d3'], params['out0_d3'], params['padding']
    masks = np.zeros(((ow*stride + 127)//128, 8, 16), dtype=np.uint8)
    for chunk, row in enumerate(masks):
        for lane in range(0, min(128, ow*stride - 128*chunk), stride):
            x = 128*chunk + lane
            for kx in range(kw):
                if 0 <= x + kx - pad < width:
                    row[kx, lane//8] |= 1 << (lane%8)
            row[7, lane//8] |= 1 << (lane%8)
        # Mask six passes all lanes for compaction. Mask five fixes the
        # row scale so the FP8 encoding reproduces the mask bytes exactly.
        row[6, :] = 255
        row[5, :] = 31
    raw = masks.reshape(-1, 128)
    exponent, mantissa = (raw >> 5) & 3, (raw & 31).astype(float)
    decoded = np.where(exponent < 3, (1 + mantissa/32) * np.exp2(-exponent.astype(float)), mantissa/128)
    decoded = np.where(raw >= 128, -decoded, decoded)
    return {'weights': np.concatenate((controls, np.concatenate((b, taps), axis=1).reshape(-1, 128))),
            'masks': decoded}
