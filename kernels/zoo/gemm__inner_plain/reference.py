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
    r0 = aten.view.default(_v(ins[0], [1, 1, 768], [768, 768, 1], 0), [-1, 768])
    r1 = aten.addmm.default(module.bias, _l(r0, 0, [1, 768], [768, 1], 0), module.weight)
    r2 = aten.view.default(_l(r1, 0, [1, 2304], [2304, 1], 0), [1, 1, 2304])
    op0 = _pick(r2, 0)  # step 0
    r0 = aten.cat.default([_v(ins[1], [1, 12, 1023, 64], [785664, 64, 768, 1], 0), _v(op0, [1, 12, 1, 64], [768, 64, 768, 1], 768)], 2)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([_v(ins[2], [1, 12, 1023, 64], [785664, 64, 768, 1], 0), _v(op0, [1, 12, 1, 64], [768, 64, 768, 1], 1536)], 2)
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 1, 2304]), "out1": _out(op1, [1, 12, 1024, 64]), "out2": _out(op2, [1, 12, 1024, 64])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params["n"]), int(params["k"])
    weight = module.weight.detach().reshape(k, n).double()
    weight = torch.nn.functional.pad(weight, (0, (-n) % 128))
    rows = weight.reshape(k, -1, 128).transpose(0, 1)
    if params['bias']:
        bias = torch.nn.functional.pad(module.bias.detach().double(), (0, (-n) % 128))
    else:
        bias = weight.new_zeros(weight.shape[-1])
    rows = torch.cat((bias.reshape(-1, 1, 128), rows), dim=1)
    digits = []
    for _ in range(2):
        _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        grid = torch.ldexp(torch.ones_like(rows[..., :1]), exponent - 5)
        digit = (rows / grid).round() * grid
        digits.append(digit)
        rows = rows - digit
    packed = torch.stack(digits, dim=2).reshape(-1, 128).float()
    return {"w": torch.nn.functional.pad(packed, (0, 0, 0, 1))}
