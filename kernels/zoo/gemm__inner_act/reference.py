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
    r0 = aten.linear.default(_v(ins[0], [1, 1, 768], [768, 768, 1], 0), module.weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu.default(_v(op0, [1, 1, 3072], [3072, 3072, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 1, 3072])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Fold normalization and pack exactly representable coefficient digits."""
    n, k = int(params["n"]), int(params["k"])
    if hasattr(module, "op1_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = getattr(module, "bias", None)

    values = weight.new_zeros(((n + 127) // 128 * 128, k + 1))
    values[:n, :k] = weight
    if params.get("bias") and bias is not None:
        values[:n, k] = bias.double().reshape(n)
    values = values.reshape(-1, 128, k + 1).permute(0, 2, 1)
    digits = 3
    rows = weight.new_zeros((values.shape[0], digits * (k + 1), 128))
    for part in range(digits):
        _, exponent = torch.frexp(values.abs())
        # Use the mantissa shared by e2/e3, and respect the e2 row's
        # subnormal grid. Recompute if rounding crosses a power of two.
        row_exp = exponent.masked_fill(values == 0, -1022).amax(dim=-1, keepdim=True)
        step = torch.ldexp(torch.ones_like(values), torch.maximum(exponent - 5, row_exp - 8))
        coarse = torch.round(values / step) * step
        _, rounded_exp = torch.frexp(coarse.abs().amax(dim=-1, keepdim=True))
        step = torch.ldexp(torch.ones_like(values), torch.maximum(exponent - 5, rounded_exp - 8))
        coarse = torch.round(values / step) * step
        rows[:, part::digits, :] = coarse
        values = values - coarse
    indices = torch.arange(rows.shape[1])
    short = ((indices // digits + 1) % 16 == 0) & (indices // digits < k)
    return {"coeff": rows[:, ~(short & (indices % digits == 2)), :].reshape(-1, 128).numpy()}
