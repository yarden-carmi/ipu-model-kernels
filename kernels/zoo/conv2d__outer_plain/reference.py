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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 64, 56, 56])}
# ---- end of the frozen reference ----


def fold(module, **params):
    if params['h'] in (28, 56) and params['cin'] <= 64 and params['cout'] <= 128 and params['kh'] == params['kw'] == 3 and params['stride'] == params['padding'] == 1:
        weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
        cin, cout, groups = (params[k] for k in ('cin', 'cout', 'groups'))
        bias = getattr(module, 'op0_bias', getattr(module, 'bias_vec', getattr(module, 'bias', None)))
        bias = weight.new_zeros(cout) if bias is None else bias.detach().double()
        if hasattr(module, 'op1_running_var'):
            scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
            weight = weight * scale[:, None, None, None]
            bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
        taps = weight.new_zeros((3, 3, cout, 64))
        ni, no = cin // groups, cout // groups
        for g in range(groups):
            out = slice(g * no, (g + 1) * no)
            chans = slice(g * ni, (g + 1) * ni)
            taps[:, :, out, chans] = weight[out].permute(2, 3, 0, 1)
        bias = torch.nn.functional.pad(bias, (0, 128 - cout))[None]
        def coarse(rows):
            _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exponent.double() - 6)
            return (rows / step).round().clamp(-63, 63) * step

        # The e2 path uses two digits for every tap, without rescaling.
        pairs = [((0, 1), (2, 1)), ((1, 0), (1, 2)), ((0, 2), (2, 0)), ((0, 0), (2, 2))]
        wide = [coarse(bias), bias - coarse(bias)]
        for a, b in pairs + [((1, 1), None)]:
            raw = torch.cat((taps[a], taps[b] if b else torch.zeros_like(taps[a])), -1)
            high = coarse(raw)
            wide.append(torch.stack((high, raw - high), 1).flatten(0, 1))
        wide.append(torch.zeros_like(bias))
        def digit(rows):
            _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exponent.double() - 7)
            high = (rows / step).round().clamp(-127, 127) * step
            narrow = (rows / (step / 2)).round().clamp(-127, 127) * (step / 2)
            return torch.where(((rows - narrow)**2).sum(-1, keepdim=True) <
                               ((rows - high)**2).sum(-1, keepdim=True), narrow, high)
        # Interleave high and residual rows so each tap pair is loaded once.
        # Use a representable inverse scale per output channel, chosen to
        # minimize weight error in the pairs kept as a single digit.
        inverse = torch.arange(32, 64, device=weight.device, dtype=weight.dtype) / 32
        scales = inverse[:, None, None]
        loss = weight.new_zeros((32, cout))
        for a, b in pairs:
            raw = torch.cat((taps[a], taps[b]), -1)
            err = ((digit(raw / scales) * scales - raw)**2).sum(-1)
            loss += err
        inverse = inverse[loss.argmin(0)]
        taps = taps / inverse[:, None]
        bias[:, :cout] /= inverse
        high_bias = digit(bias)
        rows = []
        for i, (a, b) in enumerate(pairs):
            raw = torch.cat((taps[a], taps[b]), -1)
            high = digit(raw)
            rows.append(high)
        center = taps[1, 1]
        high = digit(center)
        # The matching second copy of the center input is scaled by 1/64.
        rows.append(torch.cat((high, 64 * (center - high)), -1))
        edges = []
        if cin == cout == 64 and params['w'] >= 3:
            for ey in range(3):
                for ex in range(3):
                    if (ey, ex) == (1, 1):
                        continue
                    valid = [taps[y, x] for y in range(3) for x in range(3)
                             if not (ey == 0 and y == 0 or ey == 2 and y == 2
                                     or ex == 0 and x == 0 or ex == 2 and x == 2)]
                    edges.extend(digit(torch.cat((a, b), -1))
                                 for a, b in zip(valid[::2], valid[1::2]))
        return {'weights': torch.cat((high_bias, bias - high_bias, *rows,
                                      torch.nn.functional.pad(inverse, (0, 128 - cout))[None], *wide, *edges))}
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
    bias = getattr(module, 'op0_bias', getattr(module, 'bias_vec', getattr(module, 'bias', None)))
    bias = weight.new_zeros(weight.shape[0]) if bias is None else bias.detach().double()
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    co, ci, kh, kw = weight.shape
    chunks = (ci + 127) // 128
    blocks = (co + 127) // 128
    dot = ci != 64 and (co < ci or co <= 32) and co <= 128
    precise = ci == 128 and kh == kw == 3 and not dot
    panel = chunks * co if dot else (ci + 15) // 16 * 16 * (1 + precise)
    rows = weight.new_zeros((blocks, 1 + kh * kw * panel, 128))
    if dot:
        padded = weight.new_zeros((co, chunks * 128, kh, kw))
        padded[:, :ci] = weight
        rows[0, 1:] = padded.view(co, chunks, 128, kh, kw).permute(3, 4, 1, 0, 2).reshape(-1, 128)
    else:
        padded = weight.new_zeros((blocks * 128, ci, kh, kw))
        padded[:co] = weight
        taps = rows[:, 1:].view(blocks, kh, kw, panel, 128)
        taps[:, :, :, :ci] = (
            padded.view(blocks, 128, ci, kh, kw).permute(0, 3, 4, 2, 1)
        )
        if precise:
            raw = taps[..., :ci, :].clone()
            _, exponent = torch.frexp(raw.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exponent.double() - 6)
            high = (raw / step).round().clamp(-63, 63) * step
            taps[..., :ci, :] = high
            taps[..., ci:, :] = raw - high
    if params.get("bias"):
        rows[:, 0] = torch.nn.functional.pad(bias.reshape(-1), (0, blocks * 128 - co)).view(blocks, 128)
    return {"weights": rows.reshape(-1, 128)}
