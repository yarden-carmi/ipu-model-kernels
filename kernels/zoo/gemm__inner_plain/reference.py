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
    r0 = aten.linear.default(_v(ins[0], [1, 1500, 384], [576000, 384, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([module.op1_const0, _v(op0, [1, 6, 1500, 64], [576000, 96000, 64, 1], 0)], -2)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 6, 1500, 64])}
# ---- end of the frozen reference ----


def fold(module, **params):
    k, n = int(params["k"]), int(params["n"])
    if hasattr(module, "op0_weight"):
        scale = module.op1_lambda1.detach().reshape(n).double()
        weight = module.op0_weight.detach().reshape(n, k).double() * scale[:, None]
        bias = module.op0_bias.detach().reshape(n).double() * scale if params["bias"] else weight.new_zeros(n)
    else:
        raw = module.weight.detach()
        # The full lane-tile merge is recorded as addmm (K by N); the
        # inherited partial-tile records supply linear's N-by-K constants.
        if params.get("weight_kn", False):
            weight = raw.reshape(k, n).T.double()
        else:
            weight = raw.reshape(n, k).double()
        bias = module.bias.detach().reshape(n).double() if params["bias"] else weight.new_zeros(n)
    d = int(params["out0_d3"])
    columns = torch.cat((bias[:, None], weight), dim=1).T
    columns = torch.nn.functional.pad(columns, (0, (-n) % d)).reshape(k + 1, -1, d).transpose(0, 1)
    if d == 64:
        zero = torch.zeros_like(columns[:1])
        following = torch.cat((columns[1:], zero))
        rows = torch.cat((torch.cat((columns, following), dim=-1),
                          torch.cat((zero, columns[:1]), dim=-1)))
    else:
        rows = torch.nn.functional.pad(columns, (0, (-d) % 128)).reshape(-1, k + 1, (d + 127) // 128, 128)
        rows = rows.transpose(1, 2).reshape(-1, k + 1, 128)
    return {"w": torch.nn.functional.pad(rows.reshape(-1, 128).float(), (0, 0, 0, 1))}
