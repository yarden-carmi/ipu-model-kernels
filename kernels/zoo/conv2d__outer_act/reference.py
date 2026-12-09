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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 224, 224], [3211264, 50176, 224, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op0, [1, 64, 224, 224], [3211264, 50176, 224, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 64, 224, 224])}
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


def old_fold(module, **params):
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
    else:
        extra = [np.zeros(((cout % 128) * kh * kw * ((cin + 127) // 128), 128))]
    return {'weights': np.concatenate([np.full((1, 128), -3.75), values] + extra)}

def fold(module, **params):
    width, height = params['in0_d3'], params['in0_d2']
    pack = 1
    chunks = (width + 127) // 128
    dense = pack > 1 and pack * width == 128 and width % 16 == 0
    w = module.weight.detach().double()
    indices = []
    masks = [w.new_zeros(128)]
    lanes = torch.arange(128)
    for chunk in range(chunks):
        x = lanes % width if chunks == 1 else lanes + 128 * chunk
        active = lanes < pack * width if chunks == 1 else x < width
        for ky in (-1, 0, 1):
            for kx in (-1, 0, 1):
                horizontal = active & (x + kx >= 0) & (x + kx < width)
                local = ((lanes // width + ky >= 0) & (lanes // width + ky < pack)) if pack > 1 else ((lanes + kx >= 0) & (lanes + kx < 128))
                spill = (pack > 1 and ky != 0) or (chunks == 2 and kx != 0)
                if dense:
                    local = torch.ones_like(horizontal)
                    spill = False
                masks.append((horizontal & local).to(w.dtype))
                if chunk == 0:
                    indices.append(3 * (ky + 1) + kx + 1)
                if spill:
                    masks.append((horizontal & ~local).to(w.dtype))
                    if chunk == 0:
                        indices.append(indices[-1])
    if pack > 1 and not dense:
        order = [0, 2, 4, 1, 3, 5, 6, 7, 8, 9, 11, 13, 10, 12, 14]
        indices = [indices[i] for i in order]
        masks = [masks[0], *(masks[i + 1] for i in order)]
        indices = [indices[i] for i in (0, 1, 2, 6, 7, 8, 9, 10, 11)]
    taps = w.flatten(2)[:, :, indices].flatten(1)
    if pack == chunks == 1 and w.shape[1] <= 126:
        panels = torch.nn.functional.pad(taps, (0, -taps.shape[1] % 126))
        panels = torch.nn.functional.pad(panels.reshape(w.shape[0], -1, 126), (0, 2))
    else:
        panels = torch.nn.functional.pad(taps, (0, -taps.shape[1] % 128))
        panels = panels.reshape(w.shape[0], -1, 128)
    bias = module.bias.double()[:, None, None].expand(-1, 1, 128)
    def split(rows, high_precision=False):
        _, e = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(e.double() - 5)
        part = (rows / step).round().clamp(-32, 32) * step
        if high_precision:
            pos = torch.arange(128, device=rows.device) % 9
            skip = ((pos == 0) | (pos == 6)).reshape(1, 1, 128)
            _, re = torch.frexp(rows.abs())
            scale = e - 1
            exponent = torch.maximum(re - 1, scale - 2)
            quantum = torch.exp2(exponent.double() - 5)
            high = rows.sign() * torch.floor(rows.abs() / quantum + 0.5) * quantum
            high = high.clamp(-1.96875 * torch.exp2(scale.double()), 1.96875 * torch.exp2(scale.double()))
            part = torch.where(skip, high, part)
        return torch.stack((part, rows - part), dim=2).flatten(1, 2)
    weights = torch.cat((split(bias), panels if dense else split(panels)), dim=1)
    if pack == chunks == 1 and w.shape[1] <= 126:
        fast_weights = torch.cat((split(bias), split(panels, True)), dim=1)
        weights = torch.cat((weights.reshape(-1, 128), fast_weights.reshape(-1, 128)), dim=0)
    return {'weights': weights.reshape(-1, 128), 'masks': torch.stack(masks)}

def _fast_weights(weight, bias):
    co, ci, _, _ = weight.shape
    padded_bias = weight.new_zeros((1, 128))
    padded_bias[0, :co] = bias
    rows = [padded_bias]
    for y in (-1, 0, 1):
        for x in (-1, 0, 1):
            taps = [(dy + 1, dx + 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1)
                    if (not y or dy != y) and (not x or dx != x)]
            for i in range(0, len(taps), 2):
                block = weight.new_zeros((co, 128))
                for half, (dy, dx) in enumerate(taps[i:i + 2]):
                    block[:, 64 * half:64 * half + ci] = weight[:, :, dy, dx]
                rows.append(block)
    rows.append(weight.new_zeros((1, 128)))
    return {'weights': torch.cat(rows)}

def fold(module, **params):
    weight = module.weight
    bias = module.bias if params['bias'] else weight.new_zeros(weight.shape[0])
    if (params['cin'] <= 64 and params['cout'] <= 128 and params['groups'] == 1
            and params['stride'] == 1 and params['kh'] == params['kw'] == 3 and params['padding'] == 1):
        result = _fast_weights(weight, bias)
        interleaved = params['h'] > 32 and (params['cout'] <= 8 or params['cin'] == 64)
        if interleaved or (params['h'] > 32 and params['cin'] <= 64):
            rows = result['weights'][:-1]
            if interleaved:
                rows = rows.double()
            _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exp.double() - 6)
            high = (rows / step).round().clamp(-63, 63) * step
            low = rows - high
            if interleaved:
                first = 1 + 10 * params['cout']
                last = first + 5 * params['cout']
                high[first + 4 * params['cout']:last, 64:] = low[first + 4 * params['cout']:last, :64]
            digits = (torch.stack((high, low), dim=1).reshape(-1, 128),) if interleaved else (high, low)
            result['weights'] = torch.cat((*digits, rows.new_zeros((1, 128))))
        return result
    cout, cin, kh, kw = weight.shape
    groups = params['groups']
    total_cin = params['cin']
    depthwise = groups == total_cin == cout
    if not depthwise and groups != 1:
        expanded = weight.new_zeros((cout, total_cin, kh, kw))
        outputs = cout // groups
        for group in range(groups):
            expanded[group * outputs:(group + 1) * outputs, group * cin:(group + 1) * cin] = weight[group * outputs:(group + 1) * outputs]
        weight = expanded
        cin = total_cin
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks * 128, cin, kh, kw))
    padded[:cout] = weight
    b = weight.new_zeros(blocks * 128)
    b[:cout] = bias
    rows = []
    for block in range(blocks):
        rows.append(b[block * 128:(block + 1) * 128].reshape(1, 128))
        rows.append(padded[block * 128:(block + 1) * 128].permute(2, 3, 1, 0).reshape(-1, 128))
    rows = torch.cat(rows)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    if (depthwise and params['stride'] == 2 and cout <= 128 and kh == kw == 3
            and params['padding'] == 1 and params['in0_d2'] > 2 and params['in0_d3'] > 2
            and params['out0_d2'] * 2 == params['in0_d2'] and params['out0_d3'] * 2 == params['in0_d3']):
        high[0] = rows[0]
    if (((cin == 128 and cout % 128 == 0 and params['padding'] == 1)
         or (cin == 64 and cout == 64 and params['padding'] == 0))
            and groups == 1 and params['stride'] == 1 and kh == kw == 3):
        block_rows = 1 + kh * kw * cin
        compact = []
        for start in range(0, len(rows), block_rows):
            compact.extend((high[start:start + 1], rows[start:start + 1] - high[start:start + 1], rows[start + 1:start + block_rows]))
        return {'weights': torch.cat((*compact, rows.new_zeros((1, 128))))}
    result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    if not depthwise:
        result = torch.cat((result, result.new_zeros((1, 128))))
    return {'weights': result}
