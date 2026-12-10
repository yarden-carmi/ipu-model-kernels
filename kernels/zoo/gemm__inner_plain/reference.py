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
    r0 = aten.conv2d.default(_v(ins[0], [1, 256, 28, 28], [200704, 784, 28, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 256, 28, 28])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Fold the output scale into linear parameters, then split into radix-16 planes."""
    k, n = int(params["k"]), int(params["n"])
    if hasattr(module, "op1_running_var"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.detach().reshape(n, k)
        bias = module.bias.detach().reshape(n) if params["bias"] else weight.new_zeros(n)
    chunks = (k + 127) // 128
    vals = torch.nn.functional.pad(weight.double(), (0, chunks * 128 - k)).reshape(n, chunks, 128)
    b = torch.zeros((n, 1, 128), dtype=torch.double, device=weight.device)
    b[:, 0, :] = bias.double()[:, None]
    vals = torch.cat((b, vals), dim=1)
    exponent = torch.frexp(vals.abs().amax(dim=2, keepdim=True))[1]
    step = torch.ldexp(torch.ones_like(vals[:, :, :1]), exponent - 4)
    coarse = torch.round(vals / step) * step
    residual = vals - coarse
    tiny_bias = vals[:, 0, :].abs() < 2.0 ** -125
    coarse[:, 0, :] = torch.where(tiny_bias, vals[:, 0, :] / 2, coarse[:, 0, :])
    residual[:, 0, :] = torch.where(tiny_bias, vals[:, 0, :] / 2, residual[:, 0, :])
    # NX8 represents an all-zero row as a tiny signed value on load.
    # Opposite signs cancel; bias planes start negative to retain zero-edge accuracy.
    residual = torch.where(vals == 0, -torch.zeros_like(residual), residual)
    coarse[:, 0, :] = torch.where(vals[:, 0, :] == 0, -torch.zeros_like(coarse[:, 0, :]), coarse[:, 0, :])
    residual[:, 0, :] = torch.where(vals[:, 0, :] == 0, torch.zeros_like(residual[:, 0, :]), residual[:, 0, :])
    planes = torch.stack((coarse, residual), dim=2).reshape(-1, 128)
    return {"w": torch.nn.functional.pad(planes.float(), (0, 0, 0, 1))}
    data = torch.cat((bias[:, None], weight), dim=1)
    rows = torch.nn.functional.pad(data, (0, 0, 0, (-n) % 128))
    rows = rows.reshape(-1, 128, k + 1).transpose(1, 2)
    rows = rows.reshape(-1, 128).double()
    if not params["bias"]:
        if k <= 128:
            rows = rows / 128
            tail = n % 128
            if n > 128 and 0 < tail <= min(k, 64) and (n + 127) // 128 <= 32:
                # The short tile reduces over taps, one output channel per row.
                dots = torch.nn.functional.pad(weight[-tail:].double() / 128, (0, 128 - k))
                start = (n // 128) * (k + 1)
                rows = torch.cat((rows[:start], dots), dim=0)
        return {"direct": torch.nn.functional.pad(rows.float(), (0, 0, 0, 1))}
    exponent = torch.frexp(rows.abs().amax(dim=1, keepdim=True))[1]
    step = torch.ldexp(torch.ones_like(rows[:, :1]), exponent - 4)
    coarse = torch.round(rows / step) * step
    planes = torch.stack((coarse, rows - coarse), dim=1)
    if n <= 64:
        pn = (n + 15) // 16 * 16
        packed_bias = torch.zeros_like(planes[0, 0])
        packed_bias[:n] = planes[0, 0, :n]
        packed_bias[pn:pn + n] = planes[0, 1, :n]
        taps = torch.nn.functional.pad(planes[1:, :, :n], (0, pn - n, 0, 0, 0, k % 2))
        taps = taps.reshape(-1, 2, 2, pn).transpose(1, 2).reshape(-1, 2 * pn)
        if k in (72, 144, 240):
            split = 68 if k == 72 else (16 if k == 144 else (32 if k == 240 else k // 2))
            raw = torch.nn.functional.pad(rows[1 + split:, :n], (0, pn - n))
            raw = raw.reshape(-1, 2 * pn)
            taps = torch.cat((taps[:split], raw, taps.new_zeros(((k - split) // 2, 2 * pn))))
        planes = torch.cat((packed_bias[None], torch.nn.functional.pad(taps, (0, 128 - 2 * pn))))
    else:
        tail = n % 128
        if n > 128 and 0 < tail <= 64 and k % 2 == 0:
            split = (n // 128) * (k + 1)
            last = planes[split:, :, :tail].reshape(k + 1, 2 * tail)
            planes = torch.cat((planes[:split].reshape(-1, 128), torch.nn.functional.pad(last, (0, 128 - 2 * tail))))
        else:
            planes = planes.reshape(-1, 128)
    return {"w": torch.nn.functional.pad(planes.float(), (0, 0, 0, 1))}
