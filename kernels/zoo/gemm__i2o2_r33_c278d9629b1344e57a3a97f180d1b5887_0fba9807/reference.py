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
    r0 = aten.linear.default(_v(ins[0], [1, 1500, 512], [768000, 512, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.mul.Tensor(_v(op0, [1, 1500, 512], [768000, 512, 1], 0), 0.125)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 1500, 512])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params['n']), int(params['k'])
    weight = module.weight.detach().reshape(n, k) * 0.125
    bias = module.bias.detach().reshape(n) * 0.125 if params['bias'] else weight.new_zeros(n)
    tiles = (n + 127) // 128
    mixed = int(params['m']) >= 128 and k % 128 == 0
    packed = []
    for tile in range(tiles):
        lo, hi = tile * 128, min((tile + 1) * 128, n)
        rows = torch.cat((bias[None, lo:hi], weight[lo:hi].T), dim=0).double()
        rows = torch.nn.functional.pad(rows, (0, 128 - (hi - lo)))
        exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
        step = torch.ldexp(torch.ones_like(rows[:, :1]), exponent - 5)
        coarse = (rows / step).round() * step
        if mixed:
            # Keep the original FP32 values on unsplit rows. Spread these rows
            # across K so no one input chunk bears all the quantization error.
            coarse[4::4] = rows[4::4]
        pair = torch.stack((coarse, rows - coarse), dim=1).reshape(-1, 128)
        if mixed:
            keep = torch.arange(pair.shape[0], device=pair.device) % 8 != 1
            keep[1] = True  # The bias still uses both planes.
            pair = pair[keep]
        packed.append(pair.float())
    packed.append(weight.new_zeros((1, 128), dtype=torch.float32))
    return {'w': torch.cat(packed)}
