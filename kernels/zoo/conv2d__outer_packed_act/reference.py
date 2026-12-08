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
    r0 = aten.batch_norm.default(_v(op0, [1, 32, 112, 112], [401408, 12544, 112, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 32, 112, 112], [401408, 12544, 112, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 32, 112, 112])}
# ---- end of the frozen reference ----


def fold(module, **params):
    if hasattr(module, "weight"):
        weight = module.weight.double()
        bias = module.bias.double() if params["bias"] else weight.new_zeros(weight.shape[0])
    else:
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double() * scale[:, None, None, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, "op0_bias", None)
        if params["bias"] and conv_bias is not None:
            bias += conv_bias.double() * scale

    cout, group_cin, kh, kw = weight.shape
    cin, groups = params["cin"], params["groups"]
    depthwise = groups == cin == cout and params["in0_d1"] > 16
    if groups != 1 and not depthwise:
        expanded = weight.new_zeros((cout, cin, kh, kw))
        for g in range(groups):
            oc = slice(g * (cout // groups), (g + 1) * (cout // groups))
            expanded[oc, g * group_cin:(g + 1) * group_cin] = weight[oc]
        weight = expanded

    taps = weight.permute(2, 3, 1, 0).reshape(-1, cout)
    rows = torch.cat((bias.reshape(1, cout), taps))
    rows = torch.nn.functional.pad(rows, (0, (-cout) % 128))
    rows = rows.reshape(rows.shape[0], -1, 128).transpose(0, 1).reshape(-1, 128)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    # Each tap uses two consecutive loads, each spanning all 128 output lanes.
    digits = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    return {"weights": torch.cat((digits, digits.new_zeros((1, 128))))}
