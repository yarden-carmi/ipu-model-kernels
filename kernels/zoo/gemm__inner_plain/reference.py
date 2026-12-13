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
    return {"out0": _out(op0, [1, 1500, 512])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.weight.detach().double()
    n, k = weight.shape
    def planes(rows):
        exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
        coarse = torch.ldexp(torch.ldexp(rows, 5 - exp).round(), exp - 5)
        return torch.stack((coarse, rows - coarse), dim=-2).reshape(-1, 128).float()
    padded = torch.nn.functional.pad(weight, (0, (-k) % 128))
    chunks = padded.shape[1] // 128
    result = {"w": padded.reshape(-1, 128).float() if 2 <= chunks <= 4 else planes(padded.reshape(n, -1, 128))}
    if params["bias"]:
        b = module.bias.detach().double()[:, None].expand(-1, 128)
        result["b"] = b.float().contiguous() if 2 <= chunks <= 4 else planes(b)
    return result
    """Fold the channel scale and pack weights for the selected accumulation path."""
    k, n = int(params["k"]), int(params["n"])
    if hasattr(module, "op1_lambda1"):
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
    data = torch.nn.functional.pad(data, (0, 0, 0, (-n) % 128))
    rows = data.reshape(-1, 128, k + 1).transpose(1, 2)
    if k == 1536 and int(params['m']) == 257:
        row_exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1] - 1
        elem_exp = torch.frexp(rows.abs())[1] - 1
        step_exp = torch.maximum(row_exp - 2, elem_exp) - 5
        codes = torch.ldexp(rows.abs(), -step_exp).add(0.5).floor()
        limit = torch.ldexp(torch.full_like(rows[:, :, :1], 63 / 32), row_exp)
        hi = torch.minimum(torch.ldexp(codes, step_exp), limit).copysign(rows)
        return {"w": torch.stack((hi, rows - hi), dim=2).reshape(-1, 128).float()}
    if 2 <= n < 128 and k <= 512:
        chunks = (k + 127) // 128
        vectors = torch.nn.functional.pad(w, (0, (-k) % 128)).reshape(-1, 128)
        packed = torch.cat((rows[:, 0], vectors), dim=0)
        return {"w": torch.nn.functional.pad(packed, (0, 0, 0, max(k, n * chunks) + 1 - len(packed))).float()}
    chunks = (k + 127) // 128
    tail = n % 128
    if int(params['m']) > 1 and n >= 128 and 0 < tail and chunks <= 4 and tail * chunks + 8 < k:
        panels = rows[:-1] if params['bias'] else rows[:-1, 1:]
        vectors = torch.nn.functional.pad(w[-tail:], (0, (-k) % 128)).reshape(-1, 128)
        packed = torch.cat((panels.reshape(-1, 128), rows[-1, :1], vectors), dim=0)
        return {"w": torch.nn.functional.pad(packed, (0, 0, 0, rows.numel() // 128 - len(packed))).float()}
    if not params['bias'] and int(params['m']) > 1 and k <= 768:
        return {"w": torch.cat((rows[:, 1:].reshape(-1, 128), rows[:, 0]), dim=0).float().contiguous()}
    return {"w": rows.reshape(-1, 128).float().contiguous()}
