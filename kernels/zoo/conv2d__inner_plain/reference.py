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
    r0 = aten.conv2d.default(_v(ins[0], [1, 256, 120, 160], [4915200, 19200, 160, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 256, 120, 160])}
# ---- end of the frozen reference ----


def _legacy_fold(module, **params):
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
    cin, cout, groups = (params[k] for k in ('cin', 'cout', 'groups'))
    bias = getattr(module, 'op0_bias', getattr(module, 'bias_vec', getattr(module, 'bias', None)))
    bias = weight.new_zeros(cout) if bias is None else bias.detach().double()
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() / torch.sqrt(module.op1_running_var.double() + 0.001)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale

    co, ci, kh, kw = weight.shape
    blocks = (co + 127) // 128
    raw = weight.new_zeros((blocks, 1 + kh * kw * ci, 128))
    raw[:, 0] = torch.nn.functional.pad(bias, (0, blocks * 128 - co)).reshape(blocks, 128)
    padded = weight.new_zeros((blocks * 128, ci, kh, kw))
    padded[:co] = weight
    stride, padding = params['stride'], params['padding']
    fast = (ci <= 4 and co <= 128 and stride == 4 and padding == 3 and kw == 7
            and kh > padding
            and (params['out0_d3'] - 1) * stride - padding + kw <= params['in0_d3']
            and (params['out0_d2'] - 1) * stride - padding + kh <= params['in0_d2'])
    order = (0, 3, 2, 4, 1) if fast else (0, 3, 4, 2, 1)
    raw[:, 1:] = padded.reshape(blocks, 128, ci, kh, kw).permute(order).reshape(blocks, -1, 128)
    _, exponent = torch.frexp(raw.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent - 6)
    high = (raw / step).round().clamp(-63, 63) * step
    digits = torch.stack((high, raw - high), dim=-2)
    rows = [digits.reshape(-1, 128)]
    if fast and co <= 64:
        span = kw + stride
        pair = weight.new_zeros((kh, ci, span, 128))
        taps = weight.permute(2, 1, 3, 0)
        pair[:, :, :kw, :co] = taps
        pair[:, :, stride:, 64:64 + co] = taps
        b = weight.new_zeros((1, 128))
        b[0, :co] = b[0, 64:64 + co] = bias
        pair = torch.cat((b, pair.reshape(-1, 128)))
        _, exp = torch.frexp(pair.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp - 6)
        hi = (pair / step).round().clamp(-63, 63) * step
        rows.append(torch.stack((hi, pair - hi), dim=1).reshape(-1, 128))
    return {'weights': torch.cat((*rows, raw.new_zeros((7, 128))))}
    if kh == kw == 3 and params['stride'] <= 2 and params['padding'] <= 1:
        if params['stride'] == 1 and params['in0_d3'] <= 128 and params['out0_d3'] <= 128:
            raw = torch.cat((bias[:, None], weight.reshape(co, -1)), dim=1)
            _, exponent = torch.frexp(raw.abs())
            step = torch.exp2(exponent - 5)
            high = (raw / step).round().clamp(-31, 31) * step
            digits = torch.stack((high, raw - high), dim=-1).reshape(-1, 1)
            return {'weights': digits.expand(-1, 128).contiguous()}
        chunks = (ci + 127) // 128
        taps = torch.nn.functional.pad(weight, (0, 0, 0, 0, 0, chunks * 128 - ci))
        taps = taps.permute(0, 2, 3, 1).reshape(co, kh * kw * chunks, 128)
        rows = torch.cat((bias[:, None, None].expand(co, 1, 128), taps), dim=1)
        _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exponent.double() - 6)
        high = (rows / step).round().clamp(-63, 63) * step
        narrow = (rows / (step / 2)).round().clamp(-63, 63) * (step / 2)
        high = torch.where(((rows - narrow)**2).sum(-1, keepdim=True) <
                           ((rows - high)**2).sum(-1, keepdim=True), narrow, high)
        return {'weights': torch.stack((high, rows - high), dim=2).reshape(-1, 128)}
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

    if cin == 64 and cout <= 128 and kh == kw == 3 and params['stride'] == params['padding'] == 1:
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
    co, ci, _, _ = weight.shape
    bias = getattr(module, 'bias', None) if params['bias'] else None
    bias = weight.new_zeros(co) if bias is None else bias.detach().double()
    width = params['in0_d3']
    wide = params['stride'] == 1 or width > 128
    panel = 32 if wide else 128
    panels = (ci + panel - 1) // panel
    taps = torch.nn.functional.pad(weight, (0, 0, 0, 0, 0, panels * panel - ci))
    taps = taps.reshape(co, panels, panel, 3, 3)
    if wide:
        taps = taps.permute(0, 3, 1, 2, 4).reshape(co, 3 * panels, 96)
    else:
        taps = taps.permute(0, 3, 4, 1, 2).reshape(co, 9 * panels, panel)
    taps = torch.nn.functional.pad(taps, (0, 128 - taps.shape[-1]))

    def split(rows):
        _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exponent - 6)
        high = (rows / step).round().clamp(-63, 63) * step
        fine = (rows / (step / 2)).round().clamp(-63, 63) * (step / 2)
        high = torch.where(((rows - fine)**2).sum(-1, keepdim=True) <
                           ((rows - high)**2).sum(-1, keepdim=True), fine, high)
        return torch.stack((high, rows - high), dim=2).flatten(1, 2)

    bias_rows = split(bias[:, None, None].expand(co, 1, 128))
    # Encode the byte masks exactly in the table's fixed E2M5 format.
    # An active byte of 0x20 at the end anchors the row scale at zero.
    keep = (width - 1) % 128
    mask = [255] * 128
    for i in range(16):
        mask[16 + i] = (1 << max(0, min(8, keep - 8 * i))) - 1
    mask[-1] = 32
    def decode(byte):
        e, m = (byte >> 5) & 3, byte & 31
        value = (1 + m / 32) * 2**-e if e < 3 else m / 128
        return -value if byte & 128 else value
    return {'weights': torch.cat((bias_rows, taps), dim=1).reshape(-1, 128),
            'masks': weight.new_tensor([[decode(byte) for byte in mask]])}


def _previous_fold(module, **params):
    weight = module.weight.detach().double()
    co, ci, kh, kw = weight.shape
    bias = getattr(module, 'bias', None) if params['bias'] else None
    bias = weight.new_zeros(co) if bias is None else bias.detach().double()
    chunks = (ci + 127) // 128
    taps = torch.nn.functional.pad(weight, (0, 0, 0, 0, 0, chunks * 128 - ci))
    taps = taps.permute(0, 2, 3, 1).reshape(co, kh * kw * chunks, 128)
    phased = ci in (1, 3, 4) and params['stride'] % 4 == 0 and kw <= 8
    if phased:
        shift = {1: 2, 3: 13, 4: 0}[ci]
        padding = params['padding']
        sparse = torch.zeros_like(taps)
        for x in range(kw):
            lane = ((x - padding) % 4) * ci + shift
            sparse[:, x::kw, lane:lane + ci] = taps[:, x::kw, :ci]
        taps = sparse
    elif ci <= 4:
        sparse = torch.zeros_like(taps)
        sparse[..., :16 * ci:16] = taps[..., :ci]
        taps = sparse
    rows = torch.cat((bias[:, None, None].expand(co, 1, 128), taps), dim=1)
    _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    narrow = (rows / (step / 2)).round().clamp(-63, 63) * (step / 2)
    high = torch.where(((rows - narrow)**2).sum(-1, keepdim=True) <
                       ((rows - high)**2).sum(-1, keepdim=True), narrow, high)
    return {'weights': torch.stack((high, rows - high), dim=-2).reshape(-1, 128)}
