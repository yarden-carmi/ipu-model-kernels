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
    r0 = aten.linear.default(_v(ins[0], [1, 32, 512], [16384, 512, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([module.op1_const0, _v(op0, [1, 8, 32, 64], [16384, 2048, 64, 1], 0)], -2)
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 8, 32, 64])}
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
    w = torch.nn.functional.pad(weight, (0, (-k) % 128)).reshape(-1, 128)
    # Bias rows are indexed by the first live channel, not by spatial row.
    # The store masks any bias entries beyond the live part of a group.
    rows = bias[(torch.arange(n)[:, None] + torch.arange(128)) % n]
    if (int(params.get("out0_d0", 0)) == 1 and int(params.get("out0_d3", 0)) == 64
            and n == int(params.get("out0_d1", 0)) * 64 and (k + 127) // 128 <= 4
            and int(params["out0_d1"]) <= 32):
        heads = int(params["out0_d1"])
        spatial = int(params["out0_d2"])
        idx = torch.arange(heads)[:, None]
        lane = torch.arange(128)[None, :]
        channels = ((idx + (lane // 64) * spatial) % heads) * 64 + lane % 64
        rows = bias[channels]
        rows = torch.nn.functional.pad(rows, (0, 0, 0, n - heads))
    def split(rows):
        exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
        high = torch.ldexp(torch.ldexp(rows, 5 - exp).round(), exp - 5)
        residual = rows - high
        rexp = torch.frexp(residual.abs().amax(dim=-1, keepdim=True))[1]
        low = torch.ldexp(torch.ldexp(residual, 6 - rexp).round(), rexp - 6)
        return torch.stack((high, low), dim=1).reshape(-1, 128).float()
    return {"w": torch.nn.functional.pad(w, (0, 0, 0, 1)).float(), "b": split(rows)}
