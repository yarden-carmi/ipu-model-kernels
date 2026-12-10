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
    r0 = aten.conv2d.default(_v(ins[0], [1, 8, 1, 1], [8, 1, 1, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.hardsigmoid.default(_v(op0, [1, 16, 1, 1], [16, 1, 1, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    op1 = r_(op1, "s0")  # stored
    r0 = aten.mul.Tensor(_v(ins[1], [1, 16, 56, 56], [50176, 3136, 56, 1], 0), _v(op1, [1, 16, 1, 1], [16, 1, 1, 1], 0))
    op2 = _pick(r0, 0)  # step 1
    return {"out0": _out(op2, [1, 16, 56, 56])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = params["s0_n"], params["s0_k"]
    weight = module.weight.double().reshape(n, k)
    bias = getattr(module, "bias", None)
    if not params["s0_bias"] or bias is None:
        bias = weight.new_zeros(n)
    groups = (k + 127) // 128
    rows = weight.new_zeros((n, 1 + 2 * groups, 128))
    rows[:, 0, 0] = bias
    padded = torch.nn.functional.pad(weight, (0, groups * 128 - k)).reshape(n, groups, 128)
    exponent = torch.frexp(padded.abs())[1]
    peak = exponent.amax(-1, keepdim=True)
    grid = torch.ldexp(torch.ones_like(padded), peak - 7)
    limit = torch.ldexp(torch.full_like(padded[..., :1], 127 / 128), peak)
    high = (torch.round(padded / grid) * grid).clamp(-limit, limit)
    rows[:, 1::2] = high
    rows[:, 2::2] = padded - high
    bound = weight.new_full((1, 128), 3)
    bound[0, 1] = -2
    return {"w": torch.cat((bound, rows.reshape(-1, 128)))}

    """Fold batch normalization and pack scalar coefficients by channel."""
    n, k = params["s0_n"], params["s0_k"]
    if hasattr(module, "op1_running_var"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = getattr(module, "bias", None)
    if not params["s0_bias"] or bias is None:
        bias = weight.new_zeros(n)
    pad = torch.nn.functional.pad
    # Translating a block tunes its shared coefficient grid. Subtracting the
    # translation times the corresponding input sum preserves the affine map.
    group = 16
    original = pad(weight, (0, (-k) % group)).reshape(n, -1, group)
    radius = original.abs().amax(-1, keepdim=True)
    step = torch.ldexp(torch.ones_like(radius), torch.frexp(radius)[1] - 11)
    lattice = torch.arange(-511, 512, device=weight.device)

    def quantize(values):
        mx = torch.frexp(values.abs().amax(-1, keepdim=True))[1]
        exp = torch.frexp(values.abs())[1]
        grid = torch.ldexp(torch.ones_like(values), torch.maximum(exp, mx - 2) - 6)
        nearest = torch.floor(values.abs() / grid + 0.5) * grid
        return values.sign() * torch.minimum(nearest, torch.ldexp(torch.full_like(mx, 63 / 64, dtype=values.dtype), mx))

    high_chunks, low_chunks = [], []
    for orig, grid in zip(original.split(32), step.split(32)):
        candidates = (grid * lattice)[..., None]
        valid = torch.arange(orig.shape[1] * group, device=weight.device).reshape(-1, group) < k
        trial = torch.cat(((orig[..., None, :] + candidates) * valid[:, None, :], candidates), dim=-1)
        # Split the first coefficient; its input stays live in a cyclic slot.
        hi = torch.cat((quantize(trial)[..., :1], trial[..., 1:]), -1)
        rounded = quantize(hi)
        err = (rounded[..., :group] - rounded[..., group:] - orig[..., None, :]) * valid[:, None, :]
        lo = trial[..., :1] - hi[..., :1]
        err[..., :1] += lo
        drift = err.sum(-1)
        score = err.square().sum(-1) + 0.04 * drift.square() + 0.08 * candidates[..., 0].square()
        choice = score.argmin(-1, keepdim=True)
        selected = drift.gather(-1, choice).squeeze(-1)
        total = selected.sum(1, keepdim=True)
        for _ in range(5):
            for block in range(orig.shape[1]):
                others = total - selected[:, block, None]
                pick = (score[:, block] + 0.06 * (others + drift[:, block]).square()).argmin(-1, keepdim=True)
                choice[:, block] = pick
                new_drift = drift[:, block].gather(-1, pick)
                selected[:, block] = new_drift[:, 0]
                total = others + new_drift
        selected_hi = hi.gather(2, choice[..., None].expand(-1, -1, 1, group + 1)).squeeze(2)
        last = (k - 1) % group + 1
        selected_hi[:, -1, last] = selected_hi[:, -1, group]
        if last != group:
            selected_hi[:, -1, group] = 0
        high_chunks.append(pad(selected_hi, (0, 127 - group)))
        low_chunks.append(lo.gather(2, choice[..., None]).squeeze(2).squeeze(-1))
    quantum = torch.ldexp(torch.ones_like(bias), torch.frexp(bias.abs())[1] - 5)
    hi_bias = torch.round(bias / quantum) * quantum
    low = torch.cat(((bias - hi_bias)[:, None], torch.cat(low_chunks)), dim=1)
    return {"w": torch.cat((pad(hi_bias.reshape(n, 1, 1), (0, 127)),
                            pad(low[:, None], (0, 128 - low.shape[-1])),
                            torch.cat(high_chunks)), dim=1).reshape(-1, 128)}
