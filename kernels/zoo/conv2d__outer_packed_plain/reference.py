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
    r0 = aten.conv2d.default(_v(ins[0], [1, 3, 224, 224], [150528, 50176, 224, 1], 0), module.op0_weight, None, [32, 32])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([module.op1_class_embedding, _v(op0, [1, 49, 768], [37632, 1, 49], 0)], 1)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 50, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
    cin, cout, groups = (params[k] for k in ('cin', 'cout', 'groups'))
    bias = getattr(module, 'op0_bias', getattr(module, 'bias_vec', getattr(module, 'bias', None)))
    bias = weight.new_zeros(cout) if bias is None else bias.detach().double()
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() / torch.sqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None, None, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale

    co, ci, kh, kw = weight.shape
    if ci <= 4 and kw == params['stride'] == 32 and not params['padding']:
        cls = getattr(module, 'op1_class_embedding', None)
        cls = bias.new_zeros(co) if cls is None else cls.detach().double().reshape(-1)
        raw = weight.new_zeros(co, 2 + kh, 128)
        raw[:, 0, 0] = cls
        raw[:, 1, 0] = bias
        raw[:, 2:, :kw * ci] = weight.permute(0, 2, 3, 1).reshape(co, kh, kw * ci)
        taps = raw[:, 2:]
        _, exponent = torch.frexp(taps.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exponent.double() - 6)
        high = (taps / step).round().clamp(-63, 63) * step
        digits = torch.stack((high, taps - high), dim=2).flatten(1, 2)
        return {'weights': torch.cat((torch.cat((raw[:, :2], digits), dim=1).flatten(0, 1),
                                      raw.new_zeros(1, 128)))}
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
            rows.append(torch.stack((high, raw - high), 1).flatten(0, 1) if i < 3 else high)
        center = taps[1, 1]
        high = digit(center)
        # The matching second copy of the center input is scaled by 1/64.
        rows.append(torch.cat((high, 64 * (center - high)), -1))
        precise = torch.cat((high_bias, bias - high_bias, *rows, bias * 0, precise))
    return {'weights': torch.cat((precise, precise.new_zeros((1, 128))))}
