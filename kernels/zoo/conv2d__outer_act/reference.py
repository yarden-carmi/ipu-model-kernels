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
    import types
    ins = tuple(t.clone() for t in ins)  # an in-place operation below writes on its own copies
    module = types.SimpleNamespace(**{k: v.clone() if hasattr(v, 'clone') else v
                                      for k, v in vars(module).items()})
    r0 = aten.conv2d.default(_v(ins[0], [1, 128, 28, 28], [100352, 784, 28, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op0, [1, 256, 28, 28], [200704, 784, 28, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 256, 28, 28])}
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
    groups = params['groups']
    cin = params['cin']
    # the call may be a piece of the operation: its own cout and cin/groups
    weight = weight[-params['cout']:, :cin // groups]
    bias = bias[-params['cout']:]
    cout, ni, kh, kw = weight.shape
    taps = weight.new_zeros((kw, kh, cin, cout), dtype=torch.double)
    outputs = cout // groups
    for group in range(groups):
        channels = slice(group * outputs, (group + 1) * outputs)
        taps[:, :, group * ni:(group + 1) * ni, channels] = weight[channels].permute(3, 2, 1, 0)
    rows = torch.cat((bias.double().reshape(1, cout), taps.reshape(-1, cout)))
    rows = torch.nn.functional.pad(rows, (0, (-cout) % 128))
    rows = rows.reshape(rows.shape[0], -1, 128).transpose(0, 1)
    residual = rows
    digits = []
    for _ in range(1 if groups == cin == cout else 5):
        _, exp = torch.frexp(residual.abs().amax(dim=-1, keepdim=True))
        bits = 6 if groups == cin == cout else 4
        step = torch.exp2(exp.double() - bits)
        digit = (residual / step).round().clamp(-(2 ** bits - 1), 2 ** bits - 1) * step
        digits.append(digit)
        residual = residual - digit
    digits.append(residual)
    weights = torch.stack(digits, dim=2).reshape(rows.shape[0], -1, 128)
    return {'weights': weights}
