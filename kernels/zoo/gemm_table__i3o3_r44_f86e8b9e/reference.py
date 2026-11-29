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
    r0 = aten.conv2d.default(_v(ins[0], [1, 16, 128, 128], [262144, 16384, 128, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 64, 128, 128], [1048576, 16384, 128, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.silu_.default(_v(op1, [1, 64, 128, 128], [1048576, 16384, 128, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 64, 128, 128])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Fold inference batch normalization and split coefficients into two digits."""
    n, k = params['n'], params['k']
    source = getattr(module, 'op0_weight', getattr(module, 'weight', None))
    weight = source.double().reshape(n, k)
    source_bias = getattr(module, 'op0_bias', getattr(module, 'bias', None))
    bias = weight.new_zeros(n) if source_bias is None else source_bias.double().reshape(n)
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None]
        bias = (bias - module.op1_running_mean.double()) * scale + module.op1_bias.double()
    if not params['bias']:
        bias = torch.zeros_like(bias)

    if k == 16 and n == 64:
        sizes = [4, 6, 6]
        directions = weight.new_zeros(1, 128)
        main = weight.new_zeros(n, 128)
        fine = torch.zeros_like(main)
        _, exp = torch.frexp(weight.abs().amax(1, keepdim=True))
        scale = torch.ldexp(torch.ones_like(exp, dtype=weight.dtype), exp - 1)
        main[:, 127] = scale[:, 0]
        _, ef = torch.frexp(scale / 16)
        fine_scale = torch.ldexp(torch.ones_like(scale), ef - 1)
        fine[:, 126] = fine_scale[:, 0]
        v = torch.arange(-256, 257, dtype=weight.dtype, device=weight.device) * fine_scale / 256
        _, ve = torch.frexp(v.abs())
        vstep = torch.maximum(torch.ldexp(torch.ones_like(v), ve - 7), fine_scale / 64)
        candidates = (v / vstep).round() * vstep
        start = 0
        for g, count in enumerate(sizes):
            taps = weight[:, start:start + count]
            # Unequal, exactly representable slopes give the shift search more
            # distinct rounding phases than an unweighted group sum.
            base = weight.new_tensor([1., 1.34375, 0.578125, 1.109375, 0.796875, 1.59375, 0.953125])[:count]
            best_score = None
            for direction in (base.roll(i) for i in range(count)):
                residual = taps.unsqueeze(-1) - candidates[:, None, :] * direction[:, None]
                q = scale[:, :, None] / 64
                rounded = (residual.abs() / q).round().clamp(max=127) * q
                error = (rounded - residual.abs()) * residual.sign()
                # Penalize coherent errors and large shifts: projections are
                # themselves rounded when stored to scratch.
                coherent = torch.stack([error[:, p::s].sum(1).square()
                                        for s in (1, 2, 4) for p in range(s)]).amax(0)
                loss = error.square().sum(1) + 0.25 * coherent + candidates.square() * count / 1536
                loss = loss.masked_fill((residual.abs() >= scale[:, :, None] * 2).any(1), torch.inf)
                quality, indices = loss.min(1, keepdim=True)
                score = (quality / scale.square()).square().mean()
                if best_score is None or score < best_score:
                    best_score = score
                    best_direction = direction
                    common = candidates.gather(1, indices)
            directions[0, start:start+count] = best_direction
            main[:, start:start + count] = taps - common * best_direction
            fine[:, g] = common[:, 0]
            start += count
        b = weight.new_zeros(n, 128)
        b[:, 127] = bias
        rows = torch.stack((b, main, fine), dim=1).reshape(-1, 128)
        # The pipelined loop also prefetches after the last channel.
        return {'coeff': torch.cat((rows, rows[:1], directions))}

    if k == 32:
        sizes = [4, 4, 4, 3, 3, 3, 3, 2, 2, 2, 2]
        main = weight.new_zeros(n, 128)
        fine = torch.zeros_like(main)
        b = torch.zeros_like(main)
        _, exponent = torch.frexp(bias.abs())
        step = torch.ldexp(torch.ones_like(bias), exponent - 6)
        b[:, 127] = (bias / step).round() * step
        fine[:, 127] = bias - b[:, 127]
        _, exponent = torch.frexp(weight.abs().amax(1, keepdim=True))
        scale = torch.ldexp(torch.ones_like(weight[:, :1]), exponent - 1)
        main[:, 127] = scale[:, 0]
        _, exponent = torch.frexp(torch.maximum(fine[:, 127:128].abs(), scale / 32))
        fs = torch.ldexp(torch.ones_like(scale), exponent - 1)
        fine[:, 126] = fs[:, 0]
        v = fs * torch.arange(-256, 257, device=weight.device) / 256
        _, exponent = torch.frexp(v.abs())
        step = torch.maximum(torch.ldexp(torch.ones_like(v), exponent - 6), fs / 128)
        candidates = (v / step).round() * step
        start = 0
        for g, count in enumerate(sizes):
            taps = weight[:, start:start + count]
            mag = (taps[:, :, None] - candidates[:, None]).abs()
            _, exponent = torch.frexp(mag)
            step = torch.maximum(torch.ldexp(torch.ones_like(mag), exponent - 6), scale[:, :, None] / 128)
            rounded = torch.minimum((mag / step).round() * step, scale[:, :, None] * (2 - 1 / 32))
            loss = (rounded - mag).square().sum(1) + candidates.square() / 4096
            common = candidates.gather(1, loss.argmin(1, keepdim=True))
            main[:, start:start + count] = taps - common
            fine[:, g] = common[:, 0]
            start += count
        rows = torch.stack((b, main, fine), dim=1).reshape(-1, 128)
        return {'coeff': torch.cat((rows, rows[:1]))}

    blocks = (k + 31) // 32
    rows = weight.new_zeros(n, 1 + blocks, 128)
    rows[:, 0, 0] = bias
    rows[:, 1:, :32] = torch.nn.functional.pad(weight, (0, 32 * blocks - k)).reshape(n, blocks, 32)
    _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.ldexp(torch.ones_like(exponent, dtype=rows.dtype), exponent - (6 if k <= 16 else 5))
    coarse = torch.round(rows / step) * step
    if k <= 16:
        if k == 16:
            coarse[:, 0] = rows[:, 0]
        coarse[:, 1, 12:16] = rows[:, 1, 12:16]
    if k == 16:
        return {'coeff': torch.cat((coarse[:, :1], coarse[:, 1:], (rows - coarse)[:, 1:]), dim=1).reshape(-1, 128)}
    packed = torch.stack((coarse, rows - coarse), dim=2).reshape(-1, 128)
    return {'coeff': packed}
