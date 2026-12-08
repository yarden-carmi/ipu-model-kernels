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
    r0 = aten.linear.default(_v(ins[0], [1, 100, 384], [38400, 384, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu.default(_v(op0, [1, 100, 384], [38400, 384, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 100, 384])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params["n"]), int(params["k"])
    weight = module.weight.double().reshape(n, k)
    _, exponent = torch.frexp(weight.abs())
    step = torch.ldexp(torch.ones_like(weight), exponent - 4)
    coarse = torch.round(weight / step) * step
    chunks = (k + 127) // 128
    rows = torch.zeros((n, 2 * chunks + 1, 128), dtype=torch.float64)
    if params.get("bias") and getattr(module, "bias", None) is not None:
        rows[:, 0, :] = module.bias.double().reshape(n, 1)
    for chunk in range(chunks):
        start, end = chunk * 128, min(k, (chunk + 1) * 128)
        rows[:, 1 + 2 * chunk, :end-start] = coarse[:, start:end]
        rows[:, 2 + 2 * chunk, :end-start] = (weight - coarse)[:, start:end]
    return {"coeff": rows.reshape(-1, 128).numpy()}

    """Fold normalization and pack primary vectors, with residuals for precision."""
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
    h = int(params["in0_d2"])
    if False:
        groups = []
        for g, group in enumerate(rows[0].split(3)):
            weights = group[int(g == 0):].clone()
            _, exponent = torch.frexp(weights.abs().amax(dim=1, keepdim=True))
            step = torch.ldexp(torch.ones_like(weights), exponent - 4)
            coarse = torch.round(weights / step) * step
            selected = []
            for i in range(len(weights)):
                ch = 3 * g - 1 + i + int(g == 0)
                if ch == 0 or ch == k - 1 or (ch % 2 == 0 and ch != 2):
                    selected.append(i)
                else:
                    coarse[i] = weights[i]
            group[int(g == 0):] = coarse
            packed = rows.new_zeros(128 * min(2, len(group)))
            for i, part in enumerate(group):
                packed[80 * i:80 * i + n] = part[:n]
            packed = packed.view(-1, 128)
            residuals = weights - coarse
            if g == 0:
                groups.extend((packed, residuals[selected]))
            else:
                groups.extend((packed[:1], residuals[[i for i in selected if i == 0]],
                               packed[1:], residuals[[i for i in selected if i != 0]]))
        coeff = torch.cat(groups)
        groups, tail = divmod(k + 1, 3)
        capacity = 2 * groups + min(2, tail) + k
        return {"coeff": torch.cat((coeff, rows.new_zeros((capacity - len(coeff), 128)))).numpy()}
    weights = rows[:, 1:, :]
    _, exponent = torch.frexp(weights.abs().amax(dim=2, keepdim=True))
    step = torch.ldexp(torch.ones_like(weights), exponent - 4)
    coarse = torch.round(weights / step) * step
    combined = rows.new_zeros((tiles, 2 * k + 1, 128))
    combined[:, 0] = rows[:, 0]
    combined[:, 1::2] = coarse
    combined[:, 2::2] = weights - coarse
    combined = combined.reshape(-1, 128)
    return {"coeff": torch.cat((combined, rows.new_zeros((1, 128)))).numpy()}
