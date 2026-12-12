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
    r0 = aten.conv2d.default(_v(ins[0], [1, 3, 224, 224], [150528, 50176, 224, 1], 0), module.op0_weight, None, [2, 2], [3, 3])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 64, 112, 112], [802816, 12544, 112, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 64, 112, 112], [802816, 12544, 112, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 64, 112, 112])}
# ---- end of the frozen reference ----


def fold(module, **params):
    if hasattr(module, "op0_const0"):
        weight = module.op0_const0
        bias = getattr(module, "op0_const1", None) if params["bias"] else None
        if bias is None:
            bias = weight.new_zeros(weight.shape[0])
    elif hasattr(module, "weight"):
        weight = module.weight
        bias = module.bias if params["bias"] else weight.new_zeros(weight.shape[0])
    else:
        weight = module.op0_weight.double()
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, "op0_bias", None)
        if params["bias"] and conv_bias is not None:
            bias = bias + conv_bias.double() * scale
        weight = weight * scale[:, None, None, None]
    cout, cin, kh, kw = weight.shape
    if cin != 3 or cout > 64:
        blocks = (cout + 127) // 128
        packed = weight.new_zeros((blocks, 1 + cin * kh * kw, 128))
        for block in range(blocks):
            start = 128 * block
            stop = min(start + 128, cout)
            packed[block, 0, :stop-start] = bias[start:stop]
            packed[block, 1:, :stop-start] = weight[start:stop].permute(3, 2, 1, 0).reshape(-1, stop-start)
        if cout <= 64:
            values = packed[0, :, :64].double()
            _, exp = torch.frexp(values.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exp.double() - 6)
            lead = (values / step).round().clamp(-63, 63) * step
            packed = torch.cat((lead, (values - lead) * 64), dim=1)
            return {'weights': torch.cat((packed, packed.new_full((1, 128), 1 / 64)))}
        return {'weights': torch.cat((packed.flatten(0, 1), packed.new_zeros((1, 128))))}
    values = weight.new_zeros((1 + cin * kh * kw, 64), dtype=torch.float64)
    values[0, :cout] = bias
    values[1:, :cout] = weight.permute(3, 2, 1, 0).reshape(-1, cout)
    _, exp = torch.frexp(values.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    lead = (values / step).round().clamp(-63, 63) * step
    packed = torch.cat((lead, (values - lead) * 64), dim=1)
    return {'weights': torch.cat((packed, packed.new_full((1, 128), 1 / 64),
                                  packed.new_zeros((2, 128))))}
