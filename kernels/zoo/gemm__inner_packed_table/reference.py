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
    r0 = aten.conv2d.default(_v(ins[0], [1, 24, 28, 28], [18816, 784, 28, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 96, 28, 28], [75264, 784, 28, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.hardswish_.default(_v(op1, [1, 96, 28, 28], [75264, 784, 28, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 96, 28, 28])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = params["n"], params["k"]
    if hasattr(module, "op1_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = module.bias.double().reshape(n) if params['bias'] else weight.new_zeros(n)
    # Output-channel vectors, with adjacent precision digits per tap.
    rows = torch.nn.functional.pad(torch.cat((bias[:, None], weight), dim=1),
                                   (0, 0, 0, (-n) % 128))
    rows = rows.reshape(-1, 128, k + 1).transpose(1, 2)
    if params['act_out0'] in ('hardswish', 'hardsigmoid'):
        digits = []
        for _ in range(3):
            _, e = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            grid = torch.ldexp(torch.ones_like(rows[..., :1]), e - 6)
            digit = (rows / grid).round() * grid
            digits.append(digit)
            rows = rows - digit
        rows = torch.stack(digits, dim=2)
    else:
        rows = torch.stack((rows, torch.zeros_like(rows), torch.zeros_like(rows)), dim=2)
    rows = rows.reshape(-1, 128)
    packed_weights = rows

    # Clamp, sample offsets and averaging factor, then near-zero refinement.
    controls = torch.tensor([
        -15.75, -1 / 16, 1 / 256, 1 / 32, -2**-126, 1 / 512,
        1 / 8192, 1 / 8, 1 / 4, 2.5e-6, 128,
        6 if params['out0_d3'] > 8 else 12, 1, 1 / 2,
    ])[:, None].expand(-1, 128)
    if params['act_out0'] == 'hardsigmoid':
        controls = controls.clone()
        controls[0] = 3
    elif params['act_out0'] == 'hardswish':
        controls = controls.clone()
        controls[:9, :] = torch.tensor([-3.5, -3/256, 1/128, 1/4,
                                       1/32, 2**20, 43/256, 1, 1/2])[:, None]
        controls[9, :] = 3
        controls[11, :] = 1/6
    return {"w": packed_weights, "neg": controls}
