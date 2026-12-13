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
    r0 = aten.linear.default(_v(ins[0], [1, 1214, 3072], [3729408, 3072, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    op0 = r_(op0, "s0")  # stored
    r0 = aten.add.Tensor(_v(op0, [1, 1214, 768], [932352, 768, 1], 0), _v(ins[1], [1, 1214, 768], [932352, 768, 1], 0))
    op1 = _pick(r0, 0)  # step 1
    return {"out0": _out(op1, [1, 1214, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Store a bias row and K output-channel vectors per tile."""
    weight = module.weight.detach().double()
    n, k = weight.shape
    bias = module.bias.detach().double() if params["s0_bias"] else weight.new_zeros(n)
    if n % 128:
        dots = torch.nn.functional.pad(weight, (0, (-k) % 128)).reshape(n, -1, 128)
        rows = torch.cat((bias.reshape(n, 1, 1).expand(-1, -1, 128), dots), dim=1)
    else:
        dots = weight.reshape(-1, 128, k).transpose(1, 2)
        rows = torch.cat((bias.reshape(-1, 1, 128), dots), dim=1)
    rows = rows.reshape(-1, 128)
    parts = []
    for _ in range(3):
        _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        grid = torch.ldexp(torch.ones_like(rows[:, :1]), exp - 4)
        digit = (rows / grid).round() * grid
        parts.append(digit)
        rows = rows - digit
    packed = torch.stack(parts, dim=1).reshape(-1, 128)
    return {"w": torch.cat((packed, weight.new_zeros(1, 128))).float()}
