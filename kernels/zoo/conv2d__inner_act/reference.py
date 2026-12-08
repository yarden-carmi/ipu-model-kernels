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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 112, 112], [802816, 12544, 112, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op0, [1, 32, 112, 112], [401408, 12544, 112, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 32, 112, 112])}
# ---- end of the frozen reference ----

def fold(module, **params):
    width, height = params['in0_d3'], params['in0_d2']
    chunks = (width + 127) // 128
    w = module.weight.detach().double()
    indices = []
    masks = [w.new_zeros(128)]
    lanes = torch.arange(128)
    for chunk in range(chunks):
        x = lanes + 128 * chunk
        active = x < width
        for ky in (-1, 0, 1):
            for kx in (-1, 0, 1):
                horizontal = active & (x + kx >= 0) & (x + kx < width)
                local = (lanes + kx >= 0) & (lanes + kx < 128)
                masks.append((horizontal & local).to(w.dtype))
                if chunk == 0:
                    indices.append(3 * (ky + 1) + kx + 1)
                if chunks == 2 and kx != 0:
                    masks.append((horizontal & ~local).to(w.dtype))
                    if chunk == 0:
                        indices.append(indices[-1])
    taps = w.flatten(2)[:, :, indices].flatten(1)
    direct = chunks == 1 and w.shape[1] <= 126
    if direct:
        panels = torch.nn.functional.pad(taps, (0, -taps.shape[1] % 126))
        panels = torch.nn.functional.pad(panels.reshape(w.shape[0], -1, 126), (0, 2))
    else:
        panels = torch.nn.functional.pad(taps, (0, -taps.shape[1] % 128)).reshape(w.shape[0], -1, 128)
    bias = module.bias.double()[:, None, None].expand(-1, 1, 128)
    def split(rows, high_precision=False):
        _, e = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(e.double() - 5)
        part = (rows / step).round().clamp(-32, 32) * step
        if high_precision:
            pos = torch.arange(128, device=rows.device) % 9
            skip = ((pos == 0) | (pos == 6)).reshape(1, 1, 128)
            _, re = torch.frexp(rows.abs())
            scale = e - 1
            exponent = torch.maximum(re - 1, scale - 2)
            quantum = torch.exp2(exponent.double() - 5)
            high = rows.sign() * torch.floor(rows.abs() / quantum + 0.5) * quantum
            high = high.clamp(-1.96875 * torch.exp2(scale.double()), 1.96875 * torch.exp2(scale.double()))
            part = torch.where(skip, high, part)
        return torch.stack((part, rows - part), dim=2).flatten(1, 2)
    weights = torch.cat((split(bias), split(panels)), dim=1)
    if direct:
        fast = torch.cat((split(bias), split(panels, True)), dim=1)
        weights = torch.cat((weights.reshape(-1, 128), fast.reshape(-1, 128)), dim=0)
    return {'weights': weights.reshape(-1, 128), 'masks': torch.stack(masks)}
