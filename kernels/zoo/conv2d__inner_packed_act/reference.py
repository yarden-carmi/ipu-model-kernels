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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 32, 32], [65536, 1024, 32, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu.default(_v(op0, [1, 64, 32, 32], [65536, 1024, 32, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 64, 32, 32])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Pack channel-major spatial taps into scalar coefficient panels."""
    width, height = params['in0_d3'], params['in0_d2']
    pack = max(1, 128 // width)
    dense = width >= 16 and pack > 1 and height % pack == 0
    weight = module.weight.detach().double()
    cout = weight.shape[0]
    taps = weight.flatten(1)
    panels = torch.nn.functional.pad(taps, (0, -taps.shape[1] % 128)).reshape(cout, -1, 128)
    bias = module.bias.double()[:, None, None].expand(-1, 1, 128)

    def split(rows):
        _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 5)
        high = (rows / step).round().clamp(-32, 32) * step
        return torch.stack((high, rows - high), dim=2).flatten(1, 2)

    weights = torch.cat((split(bias), panels if dense and width != 16 else split(panels)), dim=1)
    x = torch.arange(128, device=weight.device)
    masks = [weight.new_zeros(128)]
    for _ in range(3):
        for dx in (-1, 0, 1):
            masks.append(((x < width) & (x + dx >= 0) & (x + dx < width)).to(weight.dtype))
    # Clear the smallest-magnitude artifact of reloading an all-zero NX8 row.
    masks.append(weight.new_full((128,), 2.0 ** -125))
    return {'weights': weights.reshape(-1, 128), 'masks': torch.stack(masks)}
