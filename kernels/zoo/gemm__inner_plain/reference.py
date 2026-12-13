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
    r0 = aten.linear.default(_v(ins[0], [1, 1500, 2048], [3072000, 2048, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 1500, 512])}
# ---- end of the frozen reference ----


def _weight_rows(module, **params):
    """Pack constants in the traversal order of the vector or dot path."""
    k, n = int(params["k"]), int(params["n"])
    if hasattr(module, "weight"):
        w = module.weight.detach().reshape(n, k).double()
        bias = getattr(module, "bias", None)
        b = bias.detach().reshape(n).double() if params["bias"] and bias is not None else w.new_zeros(n)
    elif hasattr(module, "op1_lambda1"):
        scale = module.op1_lambda1.detach().reshape(n).double()
        w = module.op0_weight.detach().reshape(n, k).double() * scale[:, None]
        b = module.op0_bias.detach().reshape(n).double() * scale if params["bias"] else w.new_zeros(n)
    else:
        source = getattr(module, "op0_weight", getattr(module, "weight", None))
        w = source.detach().double()
        if w.shape != (n, k):
            w = w.reshape(k, n).T
        bias = getattr(module, "op0_bias", getattr(module, "bias", None))
        b = bias.detach().double().reshape(n) if params["bias"] and bias is not None else w.new_zeros(n)
    data = torch.cat((b[:, None], w), dim=1)
    d0, d1 = int(params["out0_d0"]), int(params["out0_d1"])
    narrow = 2 <= n < 128 and k <= 512
    if d1 > 1 and n % 128 and not narrow:
        packed = torch.nn.functional.pad(w, (0, (-k) % 128)).reshape(n, -1, 128)
        bias_rows = (b[:, None, None] / 128).expand(-1, 1, 128)
        return {"w": torch.cat((bias_rows, packed), dim=1).reshape(-1, 128).float()}
    data = torch.nn.functional.pad(data, (0, 0, 0, (-n) % 128))
    rows = data.reshape(-1, 128, k + 1).transpose(1, 2)
    if narrow:
        packed = torch.nn.functional.pad(w, (0, (-k) % 128)).reshape(n, -1, 128)
        flat = torch.cat((rows[:, 0].reshape(1, 128), packed.reshape(-1, 128)), dim=0)
        return {"w": torch.nn.functional.pad(flat, (0, 0, 0, max(1, k + 1 - flat.shape[0]))).float().contiguous()}
    if k == 1536 and int(params["m"]) == 257 and d0 == 1 and n % 128 == 0:
        exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
        high = torch.ldexp(torch.ldexp(rows, 5 - exp).round(), exp - 5)
        return {"w": torch.stack((high, rows - high), dim=2).reshape(-1, 128).float()}
    if not params["bias"] and int(params["m"]) > 1 and k <= 4096 and d0 == 1:
        # Keep the same buffer size for both bias modes, but put all unused
        # zero rows at the end so the panel loop can skip them entirely.
        return {"w": torch.cat((rows[:, 1:].reshape(-1, 128), rows[:, 0]), dim=0).float().contiguous()}
    return {"w": rows.reshape(-1, 128).float().contiguous()}


def fold(module, **params):
    rows = _weight_rows(module, **params)["w"]
    # The board's E3 multiply path has an eightfold gain. Keep the
    # compensation in the constants so no output is rounded twice.
    return {"w": torch.cat((rows, rows / 8), dim=0)}
