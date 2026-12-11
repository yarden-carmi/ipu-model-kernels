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
    r0 = aten.linear.default(_v(ins[0], [1, 256, 512], [131072, 512, 1], 0), module.weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu.default(_v(op0, [1, 256, 2048], [524288, 2048, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 256, 2048])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Store each coefficient on two independently scaled NX8 grids."""
    n, k = int(params["n"]), int(params["k"])
    if hasattr(module, "op1_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = getattr(module, "bias", None)
    values = torch.cat((bias.double().reshape(n, 1) if params.get("bias") and bias is not None else weight.new_zeros((n, 1)), weight), dim=1)
    rows = torch.zeros(((n + 127) // 128, k + 1, 2, 128), dtype=torch.float64)
    packed = torch.zeros(((n + 127) // 128, k + 1, 128), dtype=torch.float64)
    for channel in range(n):
        packed[channel // 128, :, channel % 128] = values[channel]
    for part in range(2):
        _, exponent = torch.frexp(packed.abs().amax(dim=-1, keepdim=True))
        # An exact power-of-two maximum belongs to the higher scale already.
        scale = torch.ldexp(torch.ones_like(exponent, dtype=torch.float64), exponent - 1)
        # Use the finest subnormal grid except where the leading exponent
        # needs coarser spacing (or the maximum would round into a new scale).
        units = packed / scale
        step = torch.where(units.abs() >= 1, 1 / 32, torch.where(units.abs() >= 0.5, 1 / 64, 1 / 128))
        digit = (torch.round(units / step) * step).clamp(-63 / 32, 63 / 32) * scale
        rows[:, :, part, :] = digit
        packed = packed - digit
    return {"coeff": rows.reshape(-1, 128).numpy()}

def _old_fold(module, **params):
    n, k = int(params["n"]), int(params["k"])
    if hasattr(module, "op1_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = getattr(module, "bias", None)

    if True:
        chunks = (k + 127) // 128
        rows = torch.zeros((n, 3 * chunks + 3, 128), dtype=torch.float64)
        for channel in range(n):
            for chunk in range(chunks):
                values = weight[channel, chunk * 128:(chunk + 1) * 128]
                for part in range(3):
                    _, exponent = torch.frexp(values.abs().max())
                    step = torch.ldexp(torch.ones_like(exponent), exponent - 4)
                    coarse = torch.round(values / step) * step
                    rows[channel, 3 * chunk + part, :len(values)] = coarse
                    values = values - coarse
            if params.get("bias") and bias is not None:
                value = bias[channel].double()
                for part in range(3):
                    _, exponent = torch.frexp(value.abs())
                    step = torch.ldexp(torch.ones_like(exponent), exponent - 4)
                    coarse = torch.round(value / step) * step
                    rows[channel, 3 * chunks + part, 0] = coarse
                    value = value - coarse
        return {"coeff": rows.reshape(-1, 128).numpy()}

    values = torch.cat((bias.reshape(n, 1) if params.get("bias") and bias is not None else weight.new_zeros((n, 1)), weight), dim=1)
    _, exponent = torch.frexp(values.abs())
    step = torch.ldexp(torch.ones_like(values), exponent - 4)
    hi = torch.round(values / step) * step
    parts = torch.stack((hi, values - hi), dim=-1)
    chunks = (n + 127) // 128
    packed = torch.zeros((chunks, 2 * (k + 1), 128), dtype=parts.dtype)
    for channel in range(n):
        packed[channel // 128, :, channel % 128] = parts[channel].reshape(-1)
    return {"coeff": packed.numpy()}
