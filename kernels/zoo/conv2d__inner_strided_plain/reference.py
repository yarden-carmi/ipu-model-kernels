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
    r0 = aten.conv2d.default(_v(ins[0], [1, 1, 128, 1024], [131072, 131072, 1, 128], 0), module.op0_weight, module.op0_bias, [10, 10])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([module.op1_cls_token, module.op1_distillation_token, _v(op0, [1, 1212, 768], [930816, 1, 1212], 0)], 1)
    op1 = _pick(r0, 0)  # step 0
    op1 = r_(op1, "s0")  # stored
    r0 = aten.add.Tensor(_v(op1, [1, 1214, 768], [932352, 768, 1], 0), module.op2_position_embeddings)
    op2 = _pick(r0, 0)  # step 1
    return {"out0": _out(op2, [1, 1214, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Tile output channels; visit the filter down each input column."""
    w = module.op0_weight.detach()[:, 0].permute(0, 2, 1)
    c, kw, kh = w.shape
    pad = (-c) % 128
    w = torch.nn.functional.pad(w, (0, 0, 0, 0, 0, pad))
    w = w.reshape(-1, 128, kw, kh).permute(0, 2, 3, 1).reshape(-1, 128)

    pos = module.op2_position_embeddings.detach()
    prefix = torch.cat((module.op1_cls_token, module.op1_distillation_token), dim=1)
    patches = pos[:, 2:] + module.op0_bias if params["s0_bias"] else pos[:, 2:]
    addends = torch.cat((pos[:, :2] + prefix, patches), dim=1)
    addends = torch.nn.functional.pad(addends, (0, pad)).reshape(-1, 128)
    def split(rows):
        _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exponent.double() - 6)
        hi = (rows / step).round().clamp(-63, 63) * step
        return torch.stack((hi, rows - hi), dim=1).reshape(-1, 128).float()

    return {"weights": torch.cat((split(w), w.new_zeros(1, 128))), "addends": split(addends)}
