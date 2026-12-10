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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 74, 98], [464128, 7252, 98, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 64, 74, 98])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
    cin, cout, groups = (params[k] for k in ('cin', 'cout', 'groups'))
    bias = getattr(module, 'op0_bias', getattr(module, 'bias_vec', getattr(module, 'bias', None)))
    bias = weight.new_zeros(cout) if bias is None else bias.detach().double()
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() / torch.sqrt(module.op1_running_var.double() + 0.001)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale

    co, ci, kh, kw = weight.shape
    if 128 < cin <= 256 and cout <= 96:
        # Stream coefficients in output-channel order. For a short final
        # chunk use one fine, signed 8-bit digit rather than two digits.
        chunks = (ci + 127) // 128
        taps = torch.nn.functional.pad(weight, (0, 0, 0, 0, 0, chunks * 128 - ci))
        taps = taps.permute(2, 3, 0, 1).reshape(kh, kw, co, chunks, 128)
        bias_row = torch.nn.functional.pad(bias, (0, 128 - co))[None]

        def split(rows):
            _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exponent.double() - 6)
            high = (rows / step).round().clamp(-63, 63) * step
            narrow = (rows / (step / 2)).round().clamp(-63, 63) * (step / 2)
            high = torch.where(((rows - narrow)**2).sum(-1, keepdim=True) <
                               ((rows - high)**2).sum(-1, keepdim=True), narrow, high)
            return torch.stack((high, rows - high), dim=-2).reshape(-1, 128)

        digits = split(taps).reshape(kh, kw, co, 2 * chunks, 128)
        if 128 < ci <= 192:
            tail = taps[..., -1, :]
            _, exponent = torch.frexp(tail.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exponent.double() - 7)
            high = (tail / step).round().clamp(-127, 127) * step
            narrow = (tail / (step / 2)).round().clamp(-127, 127) * (step / 2)
            digits[..., 2, :] = torch.where(
                ((tail - narrow)**2).sum(-1, keepdim=True) < ((tail - high)**2).sum(-1, keepdim=True),
                narrow, high)
            digits = digits[..., :3, :]
        return {'weights': torch.cat((split(bias_row), digits.reshape(-1, 128), bias_row * 0))}

    blocks = (co + 127) // 128
    panel = (ci + 15) // 16 * 16
    padded = weight.new_zeros((blocks * 128, ci, kh, kw))
    padded[:co] = weight
    raw = weight.new_zeros((blocks, 1 + kh * kw * panel, 128))
    raw[:, 0] = torch.nn.functional.pad(bias.reshape(-1), (0, blocks * 128 - co)).view(blocks, 128)
    raw[:, 1:].view(blocks, kh, kw, panel, 128)[:, :, :, :ci] = (
        padded.view(blocks, 128, ci, kh, kw).permute(0, 3, 4, 2, 1)
    )
    if (cin <= 128 and cin % 16 == 0 and cout <= 128 and kh == kw == 3
            and params['stride'] == params['padding'] == 1
            and params['in0_d2'] < 128 and params['out0_d2'] == params['in0_d2']
            and params['out0_d3'] == params['in0_d3']):
        # Group the vertical coefficients of each input row together.
        taps = raw[:, 1:].reshape(blocks, kh, kw, panel, 128)
        raw = torch.cat((raw[:, :1], taps.permute(0, 2, 3, 1, 4).reshape(blocks, -1, 128)), dim=1)
    _, exponent = torch.frexp(raw.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent.double() - 6)
    high = (raw / step).round().clamp(-63, 63) * step
    narrow = (raw / (step / 2)).round().clamp(-63, 63) * (step / 2)
    high = torch.where(((raw - narrow)**2).sum(-1, keepdim=True) < ((raw - high)**2).sum(-1, keepdim=True), narrow, high)
    if cin == 3 or cin == 256:
        # A fixed grid with four mantissa bits is exactly representable in
        # every supported input format, including E3M4.
        step = torch.exp2(exponent.double() - 5)
        high = (raw / step).round().clamp(-31, 31) * step
    precise = torch.stack((high, raw - high), dim=-2).reshape(-1, 128)

    if False and cin == 64 and cout <= 128 and kh == kw == 3 and params['stride'] == params['padding'] == 1:
        taps = weight.new_zeros((3, 3, cout, 64))
        ni, no = cin // groups, cout // groups
        for g in range(groups):
            out = slice(g * no, (g + 1) * no)
            chans = slice(g * ni, (g + 1) * ni)
            taps[:, :, out, chans] = weight[out].permute(2, 3, 0, 1)
        bias = torch.nn.functional.pad(bias, (0, 128 - cout))[None]
        def digit(rows):
            _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exponent.double() - 7)
            high = (rows / step).round().clamp(-127, 127) * step
            narrow = (rows / (step / 2)).round().clamp(-127, 127) * (step / 2)
            return torch.where(((rows - narrow)**2).sum(-1, keepdim=True) <
                               ((rows - high)**2).sum(-1, keepdim=True), narrow, high)
        high_bias = digit(bias)
        # Interleave high and residual rows so each tap pair is loaded once.
        pairs = [((0, 1), (2, 1)), ((1, 0), (1, 2)), ((0, 2), (2, 0)), ((0, 0), (2, 2))]
        rows = []
        for i, (a, b) in enumerate(pairs):
            raw = torch.cat((taps[a], taps[b]), -1)
            high = digit(raw)
            rows.append(torch.stack((high, raw - high), 1).flatten(0, 1) if i < 2 else high)
        center = taps[1, 1]
        high = digit(center)
        # The matching second copy of the center input is scaled by 1/64.
        rows.append(torch.cat((high, 64 * (center - high)), -1))
        precise = torch.cat((high_bias, bias - high_bias, *rows, bias * 0, precise))
    return {'weights': torch.cat((precise, precise.new_zeros((1, 128))))}


def fold(module, **params):
    weight = module.weight.detach().double()
    cout = weight.shape[0]
    bias = getattr(module, 'bias', None)
    bias = bias.detach().double() if params['bias'] and bias is not None else weight.new_zeros(cout)
    def split(rows):
        _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exponent.double() - 6)
        high = (rows / step).round().clamp(-63, 63) * step
        narrow = (rows / (step / 2)).round().clamp(-63, 63) * (step / 2)
        high = torch.where(((rows - narrow) ** 2).sum(-1, keepdim=True) <
                           ((rows - high) ** 2).sum(-1, keepdim=True), narrow, high)
        return torch.stack((high, rows - high), dim=-2)

    # Keep independent coefficient scales on narrow images and longer sums.
    if params['in0_d3'] > 64 and cout <= 64 and params['cin'] <= 64 and params['cin'] % 2 == 0:
        taps = torch.nn.functional.pad(weight.permute(2, 1, 3, 0), (0, 64 - cout))
        l, m, r = taps.unbind(2)
        z = torch.zeros_like(l)
        pairs = torch.stack([torch.cat(ab, dim=-1) for ab in ((l,z), (m,l), (r,m), (z,r))], dim=2)
        digits = split(pairs).reshape(-1, 128)
        bias_row = torch.nn.functional.pad(bias, (0, 64 - cout)).repeat(2)
        return {'weights': torch.cat((split(bias_row), digits, weight.new_zeros((1, 128))))}
    taps = weight.permute(2, 1, 3, 0).reshape(-1, cout)
    rows = torch.nn.functional.pad(torch.cat((bias[None], taps)), (0, 128 - cout))
    digits = split(rows).reshape(-1, 128)
    return {'weights': torch.cat((digits, rows.new_zeros((1, 128))))}
