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
    r0 = aten.linear.default(_v(ins[0], [1, 1214, 768], [932352, 768, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.gelu.default(_v(op0, [1, 1214, 3072], [3729408, 3072, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 1214, 3072])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params['n']), int(params['k'])
    if hasattr(module, 'op1_weight'):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = module.bias.double() if params['bias'] else None
    if bias is None:
        bias = weight.new_zeros(n)
    # Layout: channel tile, bias or reduction tap, coarse or residual, lane.
    coeff = torch.cat((bias.reshape(n, 1), weight), dim=1)
    coeff = torch.nn.functional.pad(coeff, (0, 0, 0, (-n) % 128))
    coeff = coeff.reshape(-1, 128, k + 1).transpose(1, 2)
    _, exponent = torch.frexp(coeff.abs().amax(dim=-1, keepdim=True))
    _, lane_exponent = torch.frexp(coeff.abs())
    step = torch.ldexp(torch.ones_like(coeff), torch.maximum(lane_exponent, exponent - 2) - 6)
    limit = torch.ldexp(torch.full_like(coeff, 63.0), exponent - 6)
    coarse = ((coeff.abs() / step + 0.5).floor() * step).minimum(limit).copysign(coeff)
    rows = torch.stack((coarse, coeff - coarse), dim=2).reshape(-1, 128)
    return {
        'coeff': torch.nn.functional.pad(rows, (0, 0, 0, 1)),
        'guard': weight.new_full((1, 128), -3.96875),
    }

    chunks = (k + 127) // 128
    rows = torch.zeros((n, 5 * chunks + 5, 128), dtype=torch.float64)
    for channel in range(n):
        for chunk in range(chunks):
            values = weight[channel, chunk * 128:(chunk + 1) * 128]
            for part in range(5):
                _, exponent = torch.frexp(values.abs().max())
                step = torch.ldexp(torch.ones_like(exponent), exponent - 4)
                coarse = torch.round(values / step) * step
                rows[channel, 5 * chunk + part, :len(values)] = coarse
                values = values - coarse
        if bias is not None:
            value = bias[channel]
            for part in range(5):
                _, exponent = torch.frexp(value.abs())
                step = torch.ldexp(torch.ones_like(exponent), exponent - 4)
                coarse = torch.round(value / step) * step
                rows[channel, 5 * chunks + part, 0] = coarse
                value = value - coarse
    guard = torch.tensor([-3.96875 if params['act_out0'] == 'hardswish' else 3.0, -1/64, 1/16384, 1/512, 2**-28, 1/32768, -2**-16, 2**-16, 0.5, -15.75, -31/512, 1/256, 1/32, -2**-126, 2**-12])[:, None].expand(-1, 128)
    return {'coeff': rows.reshape(-1, 128), 'guard': guard}

    n, k = params["n"], params["k"]
    if hasattr(module, "op1_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = module.bias.double().reshape(n) if params['bias'] else weight.new_zeros(n)
    pad = (-2 * n) % 128
    zero = torch.zeros_like(weight)
    w = torch.stack((torch.cat((weight, zero)), torch.cat((zero, weight))))
    w = torch.nn.functional.pad(w, (0, 0, 0, pad))
    w = w.reshape(2, -1, 128, k).permute(1, 0, 3, 2).reshape(-1, 128)
    b = torch.nn.functional.pad(bias.repeat(2), (0, pad)).reshape(-1, 128)
    def split(x):
        _, e = torch.frexp(x.abs().amax(dim=1, keepdim=True))
        step = torch.ldexp(torch.ones_like(x), e - 6)
        h = (x / step).round() * step
        rem = x - h
        _, e2 = torch.frexp(rem.abs().amax(dim=1, keepdim=True))
        step2 = torch.ldexp(torch.ones_like(rem), e2 - 6)
        h2 = (rem / step2).round() * step2
        return torch.stack((h, h2, rem - h2), dim=1).reshape(-1, 128)
    rows = torch.nn.functional.pad(split(w), (0, 0, 0, 1))
    guard = torch.tensor([-3.96875, 3., -7 / 512, 1 / 256, 1 / 8])
    return {"w": rows, "b": split(b), "guard": guard[:, None].expand(-1, 128)}
