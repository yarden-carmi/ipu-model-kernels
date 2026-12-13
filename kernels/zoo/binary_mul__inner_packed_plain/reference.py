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
    r0 = aten.batch_norm.default(_v(ins[0], [1, 64, 120, 160], [1228800, 19200, 160, 1], 0), module.weight, module.bias, module.running_mean, module.running_var, False, 0.1, 0.001, True)
    op0 = _pick(r0, 0)  # step 1
    return {"out0": _out(op0, [1, 64, 120, 160])}
# ---- end of the frozen reference ----


def fold(module, **params):
    scale = module.weight.float() * torch.rsqrt(module.running_var.float() + 0.001)
    bias = module.bias.float() - module.running_mean.float() * scale
    def pack(value):
        width = params['in0_d3']
        value = torch.nn.functional.pad(value.flatten(), (0, (-value.numel()) % 4))
        groups = value.reshape(-1, 1).expand(-1, width).reshape(-1, 4 * width)
        return torch.nn.functional.pad(groups, (0, (-4 * width) % 128)).reshape(-1, 128)

    def split(rows, exponent_bits):
        # Truncate the head to its row's actual NX8 grid before computing the residual.
        magnitude = rows.abs()
        exponent = torch.floor(torch.log2(magnitude.clamp_min(torch.finfo(rows.dtype).tiny)))
        row_exponent = exponent.amax(dim=1, keepdim=True)
        grid_exponent = torch.maximum(exponent, row_exponent - (2**exponent_bits - 2))
        step = torch.exp2(grid_exponent - (7 - exponent_bits))
        head = rows.sign() * torch.floor(magnitude / step) * step
        return head, rows - head

    high, low = split(pack(scale), 3)
    bias_high, bias_low = split(pack(bias), 1)
    return {'c0': high, 'c1': bias_high, 'c2': low, 'c3': bias_low}
