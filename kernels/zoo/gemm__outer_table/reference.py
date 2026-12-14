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
    import types
    ins = tuple(t.clone() for t in ins)  # an in-place operation below writes on its own copies
    module = types.SimpleNamespace(**{k: v.clone() if hasattr(v, 'clone') else v
                                      for k, v in vars(module).items()})
    r0 = aten.conv2d.default(_v(ins[0], [1, 40, 14, 14], [7840, 196, 14, 1], 0), module.op0_weight)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 240, 14, 14], [47040, 196, 14, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.hardswish_.default(_v(op1, [1, 240, 14, 14], [47040, 196, 14, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 240, 14, 14])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = params["n"], params["k"]
    if hasattr(module, "op1_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = module.bias.double().reshape(n) if params['bias'] else weight.new_zeros(n)
    pack = 2 - params['out0_d3'] % 2
    padding = (-pack * n) % 128
    # A tile crossing the packed pixel boundary has one weight panel per pixel.
    panels = [torch.nn.functional.pad(weight, (0, 0, slot * n, (pack - 1 - slot) * n + padding))
              for slot in range(pack)]
    panels = [panel.reshape(-1, 128, k) for panel in panels]
    w = torch.stack([panel[tile].T
                     for tile in range(panels[0].shape[0])
                     for slot, panel in enumerate(panels)
                     if 128 * tile < (slot + 1) * n and slot * n < 128 * (tile + 1)]).reshape(-1, 128)
    b = torch.nn.functional.pad(bias.repeat(pack), (0, padding)).reshape(-1, 128)
    def split(x, digits):
        parts = []
        for _ in range(digits):
            _, e = torch.frexp(x.abs().amax(dim=1, keepdim=True))
            step = torch.ldexp(torch.ones_like(x), e - 5)
            part = (x / step).round() * step
            parts.append(part)
            x = x - part
        return torch.stack(parts, dim=1).reshape(-1, 128)
    rows = split(w, 5)
    guard_floor = -2.0 if params['act_out0'] == 'silu' else -3.0
    guards = torch.tensor([guard_floor, 3.0, 0.0, 1 / 512])[:, None].expand(-1, 128).contiguous()
    return {"w": rows, "b": split(b, 3), "neg": guards}
