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
    return {"out0": _out(op1, [1, 1214, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = getattr(module, 'op0_weight', getattr(module, 'weight', None)).detach().double()
    cout, cin, kh, kw = weight.shape
    end = (-cout) % 128
    weight = torch.nn.functional.pad(weight, (0, 0, 0, 0, 0, 0, 0, end))
    if cin == 1 and params['in0_d2'] == 128:
        taps = weight.reshape(-1, 128, cin, kh, kw).permute(0, 4, 3, 2, 1).reshape(-1, kh * kw * cin, 128)
    else:
        taps = weight.reshape(-1, 128, cin, kh, kw).permute(0, 3, 4, 2, 1).reshape(-1, kh * kw * cin, 128)
    bias = getattr(module, 'op0_bias', getattr(module, 'bias', None)) if params['bias'] else None
    if bias is None:
        bias = weight.new_zeros(cout)
    rows = torch.cat((torch.nn.functional.pad(bias.reshape(-1), (0, end)).reshape(-1, 1, 128), taps), dim=1).reshape(-1, 128)
    token = torch.cat((module.op1_cls_token.reshape(-1), module.op1_distillation_token.reshape(-1)))
    token = torch.nn.functional.pad(token.reshape(2, cout), (0, end)).reshape(-1, 128)
    return {'weights': torch.cat((rows, weight.new_zeros(1, 128))), 'token': token}
