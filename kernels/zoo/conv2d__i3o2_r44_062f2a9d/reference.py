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
    scale = module.op1_weight / torch.sqrt(module.op1_running_var + 1e-5)
    weight = module.op0_weight * scale[:, None, None, None]
    cout, cin, kh, kw = weight.shape
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks * 128, cin, kh, kw))
    padded[:cout] = weight
    values = padded.reshape(blocks, 128, cin, kh, kw).permute(
        0, 3, 4, 2, 1
    ).reshape(blocks, kh * kw * cin, 128)
    bias = weight.new_zeros(blocks * 128)
    bias[:cout] = module.op1_bias - module.op1_running_mean * scale
    values = torch.cat((weight.new_zeros((blocks, 1, 128)), values), dim=1)
    maximum = values.abs().amax(dim=-1, keepdim=True).clamp_min(1e-30)
    step = torch.pow(2.0, torch.floor(torch.log2(maximum)) - 4)
    high = torch.round(values / step) * step
    residual = values - high
    maximum2 = residual.abs().amax(dim=-1, keepdim=True).clamp_min(1e-30)
    step2 = torch.pow(2.0, torch.floor(torch.log2(maximum2)) - 4)
    mid = torch.round(residual / step2) * step2
    rows = weight.new_zeros((blocks, 3 * (1 + kh * kw * cin), 128))
    rows[:, 0::3] = high
    rows[:, 1::3] = mid
    rows[:, 2::3] = residual - mid
    b = bias[:cout].reshape(cout, 1).expand(cout, 128)
    bmax = b.abs().amax(dim=-1, keepdim=True).clamp_min(1e-30)
    bstep = torch.pow(2.0, torch.floor(torch.log2(bmax)) - 4)
    bh = torch.round(b / bstep) * bstep
    br = b - bh
    bmax2 = br.abs().amax(dim=-1, keepdim=True).clamp_min(1e-30)
    bstep2 = torch.pow(2.0, torch.floor(torch.log2(bmax2)) - 4)
    bm = torch.round(br / bstep2) * bstep2
    brows = torch.stack((bh, bm, br - bm), dim=1).reshape(-1, 128)
    return {"weights": torch.cat((brows, rows.reshape(-1, 128)), dim=0)}
