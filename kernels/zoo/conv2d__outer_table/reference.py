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
    r0 = aten.conv1d.default(_v(ins[0], [1, 384, 3000], [1152000, 3000, 1], 0), module.weight, module.bias, [2], [1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.gelu.default(_v(op0, [1, 192, 1500], [288000, 1500, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 192, 1500])}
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


def fold(module, **params):
    import numpy as np
    w = module.op0_weight.double()
    cout, ni, kh, kw = w.shape
    cin, groups = params['cin'], params['groups']
    bias = getattr(module, 'op0_bias', None)
    bias = w.new_zeros(cout) if bias is None else bias.double()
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
        values = np.stack((hi, rows-hi), axis=2).reshape(-1, 128)
    else:
        values = np.concatenate((hi[:, :1], rows[:, :1]-hi[:, :1], rows[:, 1:]), axis=1).reshape(-1, 128)
    return {'weights': np.concatenate((np.full((1, 128), -3.75), values))}

def fold(module, **params):
    import numpy as np
    weight = module.op0_weight.double()
    cout, cin_group, kh, kw = weight.shape
    bias0 = getattr(module, 'op0_bias', None)
    bias0 = weight.new_zeros(cout) if bias0 is None else bias0.double()
    scale = module.op1_weight.double() / (module.op1_running_var.double() + 1e-5).sqrt()
    bias = module.op1_bias.double() + (bias0 - module.op1_running_mean.double()) * scale
    weight = weight * scale[:, None, None, None]
    taps = weight.flatten(2).numpy()
    if params['groups'] == 1 and not (params['cin'] == cout == 1) and params['in0_d3'] <= 128:
        blocks = (cout + 127) // 128
        rows = np.concatenate((bias.numpy()[None], taps.transpose(2, 1, 0).reshape(-1, cout)))
        rows = np.pad(rows, ((0, 0), (0, blocks * 128 - cout)))
        rows = rows.reshape(-1, blocks, 128).transpose(1, 0, 2)
        peak = np.frexp(np.max(abs(rows), axis=-1, keepdims=True))[1] - 1
        exponent = np.frexp(abs(rows))[1] - 1
        step = np.exp2(np.maximum(exponent, peak - 6) - 4.)
        hi = np.sign(rows) * np.minimum(np.floor(abs(rows) / step + .5) * step,
                                       np.exp2(peak) * (31. / 16.))
        if params['cin'] == 192 and params['in0_d3'] == 32 and params['groups'] == 1:
            taps = rows[:, 1:].reshape(blocks, kh * kw, params['cin'], 128)
            h = hi[:, 1:].reshape(taps.shape)
            half = params['cin'] * 2 // 3
            mixed = np.concatenate((np.stack((h[:, :, :half], taps[:, :, :half] - h[:, :, :half]), axis=3).reshape(blocks, kh * kw, 2 * half, 128), taps[:, :, half:]), axis=2)
            values = np.concatenate((np.stack((hi[:, :1], rows[:, :1] - hi[:, :1]), axis=2).reshape(blocks, 2, 128), mixed.reshape(blocks, -1, 128)), axis=1).reshape(-1, 128)
        else:
            values = np.stack((hi, rows - hi), axis=2).reshape(-1, 128)
        return {'weights': np.concatenate((values, np.full((1, 128), -3.75)))}
    if params['groups'] == params['cin'] == params['cout']:
        rows = np.pad(taps[:, 0], ((0, 0), (0, 128-kh*kw)))
        rows[:, kh*kw] = bias.numpy()
        rows = rows[:, None, :]
    else:
        rows = np.concatenate((np.broadcast_to(bias.numpy()[:, None, None], (cout, 1, 128)),
                               np.pad(taps, ((0,0),(0,0),(0,128-kh*kw)))), axis=1)
    peak = np.frexp(np.max(np.abs(rows), axis=-1, keepdims=True))[1] - 1
    exponent = np.frexp(np.abs(rows))[1] - 1
    step = np.exp2(np.maximum(exponent, peak - 6) - 4.)
    hi = np.sign(rows) * np.minimum(np.floor(np.abs(rows) / step + .5) * step, np.exp2(peak) * (31. / 16.))
    result = np.stack((hi, rows-hi), axis=-2).reshape(-1, 128)
    return {'weights': np.concatenate((result, np.full((1,128), -3.75)))}


def fold(module, **params):
    import numpy as np
    w = module.weight.double().reshape(params['cout'], params['cin'], params['kw'])
    cout = w.shape[0]
    blocks = (cout + 127) // 128
    bias = getattr(module, 'bias', None)
    bias = w.new_zeros(cout) if bias is None else bias.double()
    rows = torch.cat((bias[None], w.permute(2, 1, 0).reshape(-1, cout))).numpy()
    rows = np.pad(rows, ((0, 0), (0, blocks * 128 - cout)))
    rows = rows.reshape(-1, blocks, 128).transpose(1, 0, 2)
    b = rows[:, :1]
    peak = np.frexp(np.max(np.abs(b), axis=-1, keepdims=True))[1] - 1
    step = np.exp2(np.maximum(np.frexp(np.abs(b))[1] - 1, peak - 6) - 4.)
    hi = np.sign(b) * np.minimum(np.floor(np.abs(b) / step + .5) * step,
                                 np.exp2(peak) * (31. / 16.))
    values = np.concatenate((hi, b - hi, rows[:, 1:]), axis=1).reshape(-1, 128)
    if params['stride'] == 2 and params['kw'] == 3 and params['padding'] >= 1:
        cin = params['cin']
        values = values.reshape(blocks, 2 + 3 * cin, 128)
        last_tap = rows[:, 1 + 2 * cin:]
        values[:, 2 + 2 * cin:] = np.concatenate(
            [last_tap[:, start:start + 128] for start in reversed(range(0, cin, 128))],
            axis=1,
        )
        values = values.reshape(-1, 128)
    return {'weights': np.concatenate((values, np.full((1, 128), -3.75)))}
