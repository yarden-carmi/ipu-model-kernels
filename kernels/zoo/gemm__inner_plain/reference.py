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
    r0 = aten.linear.default(_v(ins[0], [1, 1829, 1536], [2809344, 1536, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    op0 = r_(op0, "s0")  # stored
    r0 = aten.add.Tensor(_v(op0, [1, 1829, 384], [702336, 384, 1], 0), _v(ins[1], [1, 1829, 384], [702336, 384, 1], 0))
    op1 = _pick(r0, 0)  # step 1
    op1 = r_(op1, "s1")  # stored
    r0 = aten.add.Tensor(_v(op1, [1, 1829, 384], [702336, 384, 1], 0), module.op2_const0)
    op2 = _pick(r0, 0)  # step 2
    return {"out0": _out(op2, [1, 1829, 384])}
# ---- end of the frozen reference ----

def fold(module, **params):
    n, k = int(params['s0_n']), int(params['s0_k'])
    w = module.weight.detach().reshape(n, k).double()
    b = module.bias.detach().reshape(n).double() if params['s0_bias'] else w.new_zeros(n)
    rows = torch.nn.functional.pad(torch.cat((b[:, None], w), 1), (0, 0, 0, (-n) % 128))
    rows = rows.reshape(-1, 128, k + 1).transpose(1, 2)
    exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
    hi = torch.ldexp(torch.ldexp(rows, 5 - exp).round(), exp - 5)
    packed = torch.stack((hi, rows - hi), dim=2).reshape(-1, 128).float()
    c = module.op2_const0.detach().reshape(-1, n)
    c = torch.nn.functional.pad(c, (0, (-n) % 128)).reshape(-1, 128).float()
    return {'w': packed, 'const': c}
