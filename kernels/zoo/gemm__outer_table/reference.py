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
    r0 = aten.conv2d.default(_v(ins[0], [1, 96, 7, 7], [4704, 49, 7, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 576, 7, 7], [28224, 49, 7, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.hardswish_.default(_v(op1, [1, 576, 7, 7], [28224, 49, 7, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 576, 7, 7])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = params["n"], params["k"]
    if hasattr(module, 'op1_running_var'):
        scale = getattr(module, 'op1_weight', torch.ones(n)).double() / torch.sqrt(module.op1_running_var.double() + 1e-5)
        w = module.op0_weight.double().reshape(n, k) * scale[:, None]
        b = (getattr(module, 'op1_bias', torch.zeros(n)).double() - module.op1_running_mean.double() * scale).reshape(n, 1)
    else:
        w = getattr(module, 'weight', None)
        if w is None:
            w = module.op0_weight
        w = w.double().reshape(n, k)
        b = getattr(module, 'bias', getattr(module, 'op0_bias', torch.zeros(n))).double().reshape(n, 1)
    rows = torch.nn.functional.pad(w, (0, (-k) % 128)).reshape(n, -1, 128)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.ldexp(torch.ones_like(rows[..., :1]), exp - 5)
    hi = (rows / step).round() * step
    rem = rows - hi
    _, rexp = torch.frexp(rem.abs().amax(dim=-1, keepdim=True))
    rstep = torch.ldexp(torch.ones_like(rem[..., :1]), rexp - 5)
    mid = (rem / rstep).round() * rstep
    digits = torch.stack((hi, mid, rem - mid), dim=2).reshape(n, -1, 128)
    _, bexp = torch.frexp(b.abs())
    bstep = torch.ldexp(torch.ones_like(b), bexp - 4)
    bhi = (b / bstep).round() * bstep
    biases = torch.stack((bhi, b - bhi), dim=1).expand(-1, -1, 128)
    lower = -3 if params['act_out0'] in ('hardswish', 'hardsigmoid') else -7.875
    return {"w": torch.cat((biases, digits), dim=1).reshape(-1, 128),
            "neg": torch.tensor([lower, -31 / 512, 1 / 256, 1 / 32, 3])[:, None].expand(-1, 128)}
