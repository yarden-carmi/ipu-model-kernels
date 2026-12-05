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
    r0 = aten.conv2d.default(_v(ins[0], [1, 16, 1, 1], [16, 1, 1, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op0, [1, 8, 1, 1], [8, 1, 1, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 8, 1, 1])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Fuse inference batch norm and pack coarse/residual coefficient rows."""
    n, k = params['n'], params['k']
    chunks = (k + 127) // 128
    if hasattr(module, 'op0_weight'):
        scale = module.op1_weight.double() * (module.op1_running_var.double() + 1e-5).rsqrt()
        weights = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - scale * module.op1_running_mean.double()
    else:
        weights = module.weight.detach().double().reshape(n, k)
        bias = getattr(module, 'bias', None)
    if bias is None or not params['bias']:
        bias = weights.new_zeros(n)
    bias = bias.detach().double().reshape(n, 1)
    dot_path = (params['in0_d0'] == params['in0_d2'] == params['in0_d3'] == 1 and k < 128)
    if dot_path:
        rows = torch.nn.functional.pad(torch.cat((bias, weights), dim=1), (0, 127 - k))
    elif params['in0_d3'] > 128:
        rows = torch.cat((bias, weights), dim=1)[..., None].expand(-1, -1, 128)
    else:
        weights = torch.nn.functional.pad(weights, (0, chunks * 128 - k))
        rows = torch.cat((bias[..., None].expand(n, 1, 128),
                          weights.reshape(n, chunks, 128)), dim=1)
    exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
    step = torch.ldexp(torch.ones_like(rows[..., :1]), exponent - 5)
    high = torch.round(rows / step) * step
    coeff = torch.stack((high, rows - high), dim=-2).reshape(-1, 128)
    if dot_path:
        # A leading unit row supplies the bias lane; the trailing guard allows
        # the pipelined load in the last output's store word.
        coeff = torch.cat((coeff.new_ones(1, 128), coeff, coeff.new_zeros(1, 128)))
    return {'w': coeff.detach().numpy()}
