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
    r0 = aten.conv2d.default(_v(ins[0], [1, 40, 14, 14], [7840, 196, 14, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 240, 14, 14], [47040, 196, 14, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.hardswish_.default(_v(op1, [1, 240, 14, 14], [47040, 196, 14, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 240, 14, 14])}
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
    taps = torch.nn.functional.pad(weight, (0, (-k) % 128)).reshape(n, -1, 128)
    rows = torch.cat((bias[:, None, None].expand(-1, 1, 128), taps), dim=1)
    if params['act_out0'] in ('hardswish', 'hardsigmoid'):
        digits = []
        for _ in range(3):
            _, e = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            grid = torch.ldexp(torch.ones_like(rows[..., :1]), e - 6)
            digit = (rows / grid).round() * grid
            digits.append(digit)
            rows = rows - digit
        rows = torch.stack(digits, dim=1)
    rows = rows.reshape(-1, 128)
    packed_weights = torch.nn.functional.pad(rows, (0, 0, 0, 3 * n * ((k + 127) // 128 + 1) - len(rows)))

    # Clamp, sample offsets and averaging factor, then near-zero refinement.
    controls = torch.tensor([
        -15.75, -1 / 16, 1 / 256, 1 / 32, -2**-126, 1 / 512,
        1 / 8192, 1 / 8, 1 / 4, 2.5e-6, 128,
        6 if params['out0_d3'] > 8 else 12, 1, 1 / 2,
    ])[:, None].expand(-1, 128)
    if params['act_out0'] == 'hardsigmoid':
        controls = controls.clone()
        controls[0] = 3
        controls[11] = 0.1640625
    elif params['act_out0'] == 'hardswish':
        controls = controls.clone()
        controls[:9, :] = torch.tensor([-3.5, -3/256, 1/128, 1/4,
                                       1/32, 2**20, 43/256, 1, 1/2])[:, None]
        controls[9, :] = 3
        controls[11, :] = 1/6
    controls = torch.cat((controls, torch.tensor([-3., 3., 0.1640625, 0.002593994140625, 2.**-107, 2.**-126, 2.**-23])[:, None].expand(-1, 128)))
    return {"w": packed_weights, "neg": controls}
