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
    r0 = aten.conv2d.default(_v(ins[0], [1, 3, 512, 864], [1327104, 442368, 864, 1], 0), module.op0_weight, module.op0_bias, [16, 16])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([module.op1_cls_token, _v(op0, [1, 1728, 384], [663552, 1, 1728], 0), module.op1_detection_tokens], 1)
    op1 = _pick(r0, 0)  # step 0
    op1 = r_(op1, "s0")  # stored
    r0 = aten.add.Tensor(_v(op1, [1, 1829, 384], [702336, 384, 1], 0), module.op2_const0)
    op2 = _pick(r0, 0)  # step 1
    return {"out0": _out(op2, [1, 1829, 384])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.op0_weight.detach().double()
    co, ci, kh, kw = weight.shape
    blocks = (co + 127) // 128
    pad = blocks * 128 - co
    bias = module.op0_bias.detach().double() if params['s0_bias'] else weight.new_zeros(co)
    bias = torch.nn.functional.pad(bias, (0, pad)).reshape(blocks, 1, 128)
    taps = torch.nn.functional.pad(weight, (0, 0, 0, 0, 0, 0, 0, pad))
    taps = taps.reshape(blocks, 128, ci, kh, kw).permute(0, 3, 2, 4, 1).reshape(blocks, -1, 128)
    rows = torch.cat((bias, taps), dim=1)
    _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exponent - 5)
    hi = (rows / step).round().clamp(-31, 31) * step
    pieces = []
    for b in range(blocks):
        pieces.append(hi[b, :1])
        pieces.append((rows - hi)[b, :1])
        for t in range(rows.shape[1] - 1):
            pieces.append(hi[b, t + 1:t + 2])
            if t % kw % 4 != 3 and t % kw % 16 != 13:
                pieces.append((rows - hi)[b, t + 1:t + 2])
    weights = torch.cat(pieces)
    position = module.op2_const0.detach().double().reshape(-1, co).clone()
    cls = module.op1_cls_token.reshape(-1, co)
    detection = module.op1_detection_tokens.reshape(-1, co)
    position[:len(cls)] += cls
    position[-len(detection):] += detection
    return {
        'weights': torch.cat((weights, rows.new_zeros(1, 128))),
        'position': torch.nn.functional.pad(position, (0, pad)).reshape(-1, 128),
    }
