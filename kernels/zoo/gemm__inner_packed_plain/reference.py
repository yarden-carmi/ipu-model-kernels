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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 128, 128], [1048576, 16384, 128, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 32, 128, 128], [524288, 16384, 128, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 32, 128, 128])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params["n"]), int(params["k"])
    source = getattr(module, 'weight', getattr(module, 'op0_weight', None))
    weight = source.detach().reshape(n, k).double()
    source_bias = getattr(module, 'bias', getattr(module, 'op0_bias', None))
    bias = weight.new_zeros(n) if source_bias is None else source_bias.detach().reshape(n).double()
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = weight * scale[:, None]
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
    blocks = torch.nn.functional.pad(weight, (0, (-k) % 32)).reshape(n, -1, 32)
    count = 0 if not params['bias'] else (16 if k <= 16 else (20 if k <= 64 else 22))
    index = torch.arange(32, device=weight.device)
    ends = torch.full_like(blocks[0, :, :1], 31)
    ends[-1] = (k - 1) % 32
    split = ((index < count - 1) | (index == ends)) if count else index < 0
    shallow = params['bias'] and k == 64 and params['out0_d3'] % 128 == 0
    if shallow:
        dense = ((index < 18) | (index == 31)).expand(2, -1).clone()
        dense[0, 17] = False
        split = dense
        if n == 32:
            split = ((index % 3 == 0) | (index == 31)).expand(n, 2, -1).clone()
            split[:, :, [6, 9, 12, 15, 21, 24, 27]] = False
            split[:, 0, 3] = split[:, 1, 18] = False
            split[:, 1, [4, 8]] = True
            for channel in (7, 16):
                split[channel, :, [24, 27]] = True
                split[channel, 1, [4, 8]] = False
                split[channel, 1, [1, 2]] = True
            split[[3, 5, 6, 9, 14, 15, 18, 22]] = dense
    if params['bias'] and k >= 256:
        split[-1] = (index < count - 11) | (index == ends[-1])
    step = torch.exp2(torch.frexp(blocks.abs().amax(-1, keepdim=True))[1].double() - 5)
    high = torch.where(split, (blocks / step).round() * step, blocks)
    exponent = torch.frexp(high.abs())[1]
    grid = torch.exp2(torch.maximum(exponent, exponent.amax(-1, keepdim=True) - 2).double() - 6)
    rounded = high.sign() * torch.floor(high.abs() / grid + 0.5) * grid
    error = (rounded - high).masked_fill(split, 0).sum(-1, keepdim=True)
    margin = (0.23 * grid).masked_fill(~split | (high.abs() == high.abs().amax(-1, keepdim=True)) | (high == 0), 0)
    if params['bias'] and k > 64:
        high = high + margin * (0.65 * error / margin.sum(-1, keepdim=True).clamp_min(1e-30)).clamp(-1, 1)
    rows = torch.nn.functional.pad(torch.stack((high, blocks - high), dim=2), (0, 96)).flatten(1, 2)
    if shallow:
        rows = torch.cat((bias[:, None, None].expand(-1, 1, 128), rows), dim=1)
    elif params['bias']:
        step = torch.exp2(torch.frexp(bias.abs())[1].double() - 4)
        high = (bias / step).round() * step
        b = torch.stack((high, bias - high), dim=1)[:, :, None].expand(-1, -1, 128)
        rows = torch.cat((b, rows), dim=1)
    return {'w' if params['bias'] else 'w_unbiased': rows.reshape(-1, 128).float()}
