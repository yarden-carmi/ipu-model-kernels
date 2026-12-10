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
    r0 = aten.linear.default(_v(ins[0], [1, 256, 384], [98304, 384, 1], 0), module.op0_weight, module.op0_bias)
    op0 = _pick(r0, 0)  # step 0
    op0 = r_(op0, "s0")  # stored
    r0 = aten.add.Tensor(_v(op0, [1, 256, 384], [98304, 384, 1], 0), _v(ins[1], [1, 256, 384], [98304, 384, 1], 0))
    op1 = _pick(r0, 0)  # step 1
    op1 = r_(op1, "s1")  # stored
    r0 = aten.layer_norm.default(_v(op1, [1, 256, 384], [98304, 384, 1], 0), [384], module.op2_weight, module.op2_bias, 1e-12)
    op2 = _pick(r0, 0)  # step 2
    return {"out0": _out(op2, [1, 256, 384])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = params['s0_n'], params['s0_k']
    tiles = (n + 127) // 128

    def split(rows, digit_bits, count=3):
        rows = rows.double()
        exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
        bits = count * digit_bits
        mask = (1 << digit_bits) - 1
        digits = torch.ldexp(rows.abs(), bits - exp).round().long().clamp(max=(1 << bits) - 1)
        return torch.stack([
            torch.ldexp(((digits >> shift) & mask) * rows.sign(), exp + shift - bits)
            for shift in range(bits - digit_bits, -1, -digit_bits)
        ], dim=-2).float()

    def padded(x):
        return torch.nn.functional.pad(x, (0, tiles * 128 - n))

    bias = module.op0_bias if params['s0_bias'] else module.op0_weight.new_zeros(n)
    weights = padded(torch.cat((bias.reshape(1, n), module.op0_weight.reshape(n, k).T)))
    weights = weights.reshape(k + 1, tiles, 128).transpose(0, 1)
    # Six-bit digits fit the e2 row grid. For narrower formats use smaller digits.
    q = params.get('qf_in0', 2)
    bits = 6 if not isinstance(q, str) else max(2, 8 - int(q.removeprefix('e'))) if q.startswith('e') else 6
    affine = padded(torch.stack((module.op2_weight, module.op2_bias))).reshape(2, tiles, 128).transpose(0, 1)
    inv = split(torch.full((128,), 1 / params['s2_channels'], dtype=torch.float64), 6)
    stats = torch.cat((inv, torch.tensor([params['s2_eps'], 1.5, 0.5])[:, None].expand(-1, 128)))
    return {'w': split(weights, bits, 2).reshape(-1, 128),
            'affine': split(affine, 6).reshape(-1, 128), 'stats': stats.contiguous()}
