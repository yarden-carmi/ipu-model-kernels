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
    weight = module.op0_weight.double()
    conv_bias = getattr(module, 'op0_bias', None)
    bias = weight.new_zeros(weight.shape[0]) if conv_bias is None else conv_bias.double()
    if hasattr(module, 'op1_running_var'):
        scale = module.op1_weight.double() / torch.sqrt(module.op1_running_var.double() + 1e-5)
        bias = module.op1_bias.double() + (bias - module.op1_running_mean.double()) * scale
        weight = weight * scale[:, None, None, None]
    cout, cin, kh, kw = weight.shape
    h, w = params['out0_d2'], params['out0_d3']
    cap = max(2, 128 // h)
    tiles = (w + cap - 1) // cap
    pack = (w + tiles - 1) // tiles
    if cin == 64 and kh == kw == 3 and params['stride'] == params['padding'] == 1 and pack == 2:
        rows = weight.new_zeros(cout, 6, 128)
        rows[:, 0] = bias[:, None]
        for y in range(3):
            rows[:, y + 1, :64] = weight[:, :, y, 0]
            rows[:, y + 1, 64:] = weight[:, :, y, 2]
        rows[:, 4, :64] = weight[:, :, 0, 1]
        rows[:, 4, 64:] = weight[:, :, 2, 1]
        rows[:, 5, :64] = weight[:, :, 1, 1]
        return {'weights': rows.reshape(-1, 128), 'masks': weight.new_zeros(1 + 2 * ((params['out0_d2'] * params['out0_d3'] + 127) // 128), 128)}
    blocks = (cin + 127) // 128
    rows = weight.new_zeros((cout, 1 + kh * kw * blocks, 128))
    rows[:, 0] = bias[:, None]
    padded = weight.new_zeros(cout, blocks * 128, kh, kw)
    padded[:, :cin] = weight
    rows[:, 1:] = padded.reshape(cout, blocks, 128, kh, kw).permute(0, 4, 1, 3, 2).reshape(cout, -1, 128)
    if cin == 64 and kh == kw == 1 and params['padding'] == 0 and h % 4 == 0 and h <= 32 and h * w % 128:
        coeff = rows[:, 1]
        _, exponent = torch.frexp(coeff.abs().amax(dim=-1, keepdim=True))
        _, element_exp = torch.frexp(coeff.abs())
        step = torch.exp2(torch.maximum(element_exp, exponent - 2).double() - 6)
        limit = torch.exp2(exponent.double() - 1) * (2 - 1 / 32)
        high = torch.minimum(((coeff.abs() / step + 0.5).floor() * step), limit) * coeff.sign()
        # Keep the spatial panel unchanged; the tail uses the same high row
        # and a second row for its residual dot product.
        rows = torch.cat((rows, (coeff - high)[:, None]), dim=1)
    return {"weights": rows.reshape(-1, 128),
            "masks": weight.new_zeros(1 + 2 * ((params['out0_d2'] * params['out0_d3'] + 127) // 128), 128)}
