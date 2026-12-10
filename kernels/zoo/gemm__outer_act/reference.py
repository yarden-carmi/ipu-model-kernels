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
    r0 = aten.conv2d.default(_v(ins[0], [1, 16, 56, 56], [50176, 3136, 56, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 72, 56, 56], [225792, 3136, 56, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 72, 56, 56], [225792, 3136, 56, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 72, 56, 56])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Arrange a padded weight row and bias for each output channel."""
    n, k = int(params["n"]), int(params["k"])
    chunks = (k + 127) // 128
    if hasattr(module, "op1_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = getattr(module, "bias", None)
    rows = torch.zeros((n, 3 * chunks + 3, 128), dtype=torch.float64)
    for channel in range(n):
        for chunk in range(chunks):
            values = weight[channel, chunk * 128:(chunk + 1) * 128]
            _, exponent = torch.frexp(values.abs().max())
            step = torch.ldexp(torch.ones_like(exponent, dtype=values.dtype), exponent - 4)
            coarse = torch.round(values / step) * step
            rem = values - coarse
            _, exp2 = torch.frexp(rem.abs().max())
            step2 = torch.ldexp(torch.ones_like(exp2, dtype=values.dtype), exp2 - 4)
            middle = torch.round(rem / step2) * step2
            rows[channel, 3 * chunk, :len(values)] = coarse
            rows[channel, 3 * chunk + 1, :len(values)] = middle
            rows[channel, 3 * chunk + 2, :len(values)] = rem - middle
        if params.get("bias") and bias is not None:
            value = bias[channel]
            for part in range(2):
                _, exp = torch.frexp(value.abs())
                step = torch.ldexp(torch.ones_like(exp, dtype=value.dtype), exp - 4)
                coarse_bias = torch.round(value / step) * step
                rows[channel, 3 * chunks + part, 0] = coarse_bias
                value = value - coarse_bias
            rows[channel, 3 * chunks + 2, 0] = value
    return {"coeff": rows.reshape(-1, 128).numpy()}
    n, k = int(params["n"]), int(params["k"])
    tiles = (n + 127) // 128
    if hasattr(module, "op1_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = getattr(module, "bias", None)

    rows = torch.zeros((tiles, k + 1, 128), dtype=torch.float64)
    for tile in range(tiles):
        lo, hi = tile * 128, min(n, (tile + 1) * 128)
        if params.get("bias") and bias is not None:
            rows[tile, 0, :hi - lo] = bias.reshape(n)[lo:hi]
        rows[tile, 1:, :hi - lo] = weight[lo:hi].T
    h, w = int(params["in0_d2"]), int(params["in0_d3"])
    capacity = 128 // w
    pack = 1 + (capacity - 1) * int(h % capacity == 0 or (h * w == 64 and 128 % w == 0))
    pack -= int(w == 32 and h % 4 == 0 and k <= 96)
    if int(params["m"]) > 1 and k <= 32 and n <= 128 and h % pack == 0:
        weights = rows[0, 1:]
        _, exponent = torch.frexp(weights.abs().amax(dim=1, keepdim=True))
        step = torch.ldexp(torch.ones_like(exponent, dtype=weights.dtype), exponent - 4)
        coarse = torch.round(weights / step) * step
        parts = []
        compact = pack * w > 64 and n <= 80 and k >= 8
        resident = rows.new_zeros(256) if compact else None
        for i in range(k):
            if compact and i in (0, 4, 6):
                start = (0, 4, 6).index(i) * 80
                resident[start:start + n] = coarse[i, :n]
                parts.append(weights[i] - coarse[i])
            elif (not compact and (i < 15 or i == k - 1)) or (compact and ((i % 2 == 0 and i != 2) or i == k - 1)):
                parts.extend((coarse[i], weights[i] - coarse[i]))
            else:
                parts.append(weights[i])
        paired = torch.stack(parts)
        prefix = torch.cat((rows[0, :1], resident.view(2, 128))) if compact else rows[0, :1]
        padding = rows.new_zeros((2 * k + 1 - len(parts) - len(prefix), 128))
        return {"coeff": torch.cat((prefix, paired, padding)).numpy()}
    rows = rows.reshape(-1, 128)
    return {"coeff": torch.cat((rows, rows.new_zeros((1, 128)))).numpy()}
