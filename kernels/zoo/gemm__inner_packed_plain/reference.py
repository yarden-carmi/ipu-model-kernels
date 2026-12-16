# ---- frozen reference (stage 1): do not change ----
"""The call's reference: the model's own operation, written by the harness (spec §4.9 Two stages).
Each operation is the model's own ATen call with its recorded arguments; an input is read through its
recorded view with torch.as_strided."""
import torch

def _v(t, shape, stride, offset):
    """A tensor read through its recorded view (shape, stride, offset on its storage)."""
    if not stride:
        return t.reshape(shape)
    n = 1
    for d in shape:
        n *= int(d)
    top = int(offset) + sum((int(d) - 1) * int(s) for d, s in zip(shape, stride)) if n else -1
    if top >= t.numel() and n == t.numel():
        # the view reaches past the stored tensor, which holds exactly the elements it reads (a slice of a larger
        # storage the capture copied alone: a decode step's row of the key/value cache): in the view's own order
        return t.reshape(tuple(shape))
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


def _fl(t):
    """A tensor a floating-point operation reads, as FP32 when it is boolean or integer."""
    return t if t.is_floating_point() else t.float()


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
    r0 = aten.linear.default(_v(ins[0], [1, 256, 64], [16384, 64, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 256, 64])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Fold the output scale into linear parameters, then split into radix-16 planes."""
    k, n = int(params["k"]), int(params["n"])
    weight = module.weight.detach().reshape(n, k) if tuple(module.weight.shape) == (n, k) else module.weight.detach().reshape(k, n).transpose(0, 1)
    bias = module.bias.detach().reshape(n) if params["bias"] else weight.new_zeros(n)
    chunks = (k + 127) // 128
    w = torch.nn.functional.pad(weight, (0, chunks * 128 - k)).reshape(n, chunks, 128)
    b = torch.nn.functional.pad(bias[:, None], (0, 127)).unsqueeze(1)
    rows = torch.cat((b, w), dim=1).double()
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.ldexp(torch.ones_like(rows[..., :1]), exp - 5)
    hi = (rows / step).round() * step
    if k == 64 and int(params["in0_d1"]) % 2 == 0:
        rem = rows - hi
        _, rexp = torch.frexp(rem.abs().amax(dim=-1, keepdim=True))
        rstep = torch.ldexp(torch.ones_like(rem[..., :1]), rexp - 5)
        mid = (rem / rstep).round() * rstep
        return {"w": torch.stack((hi, mid, rem - mid), dim=2).reshape(-1, 128)}
    return {"w": torch.stack((hi, rows - hi), dim=2).reshape(-1, 128)}
    if n == 1 and k <= 4096:
        chunks = (k + 127) // 128
        data = torch.cat((bias.repeat(128), torch.nn.functional.pad(weight.reshape(-1), (0, chunks * 128 - k)), weight.new_ones(128))).reshape(-1, 128)
        return {"w": torch.nn.functional.pad(data, (0, 0, 0, k + 2 - data.shape[0]))}
    if False:
        chunks = (k + 31) // 32
        w = torch.nn.functional.pad(weight, (0, chunks * 32 - k)).reshape(n, chunks, 32)
        w = torch.nn.functional.pad(w, (0, 96))
        b = torch.nn.functional.pad(bias[:, None], (0, 127)).unsqueeze(1)
        data = torch.cat((b, w), dim=1).reshape(-1, 128)
        total = max(n * (chunks + 1), ((n + 127) // 128) * (k + 1)) + 1
        return {"w": torch.nn.functional.pad(data, (0, 0, 0, total - data.shape[0]))}
    data = torch.cat((bias[:, None], weight), dim=1)
    rows = torch.nn.functional.pad(data, (0, 0, 0, (-n) % 128))
    rows = rows.reshape(-1, 128, k + 1).transpose(1, 2)
    rows = rows.reshape(-1, 128)
    total = ((n + 127) // 128) * (k + 1) + 1
    return {"w": torch.nn.functional.pad(rows, (0, 0, 0, total - rows.shape[0]))}
