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
    r0 = aten.linear.default(_v(ins[0], [1, 1214, 768], [932352, 768, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.gelu.default(_v(op0, [1, 1214, 3072], [3729408, 3072, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 1214, 3072])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = params["n"], params["k"]
    weight = module.weight.detach().reshape(n, k)
    w = torch.nn.functional.pad(weight, (0, 0, 0, (-n) % 128)).reshape(-1, 128, k).transpose(1, 2).contiguous().reshape(-1, 128)
    bias = module.bias.detach() if params['bias'] else weight.new_zeros(n)
    b = torch.nn.functional.pad(bias, (0, (-n) % 128)).reshape(-1, 128)
    neg = weight.new_zeros((23, 128))
    neg[9] = -7.875 if params['act_out0'] == 'gelu' else -15.75
    neg[10] = -0.0625
    neg[11] = 0.015625
    neg[12] = 0.125
    return {"w": w, "b": b, "neg": neg}
    if hasattr(module, "op1_weight"):
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        weight = module.op0_weight.double().reshape(n, k) * scale[:, None]
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
    else:
        weight = module.weight.double().reshape(n, k)
        bias = module.bias.double().reshape(n) if params['bias'] else weight.new_zeros(n)
    weight = torch.nn.functional.pad(weight, (0, 0, 0, (-n) % 128))
    w = weight.reshape(-1, 128, k).transpose(1, 2).contiguous().reshape(-1, 128)
    b = torch.nn.functional.pad(bias, (0, (-n) % 128)).reshape(-1, 128)
    def split(x, bits=5):
        _, e = torch.frexp(x.abs().amax(dim=1, keepdim=True))
        step = torch.ldexp(torch.ones_like(x), e - bits)
        h = (x / step).round() * step
        rem = x - h
        _, e2 = torch.frexp(rem.abs().amax(dim=1, keepdim=True))
        step2 = torch.ldexp(torch.ones_like(rem), e2 - bits)
        h2 = (rem / step2).round() * step2
        return torch.stack((h, h2, rem - h2), dim=1).reshape(-1, 128)
    rows = split(w)
    if params['act_out0'] == 'silu' and params.get('out0_d3', 1) >= 64:
        # Keep two components on a finer grid; pad only at the end of the stream
        # so successive output-channel tiles stay contiguous.
        rows = split(w, bits=6).reshape(-1, 3, 128)[:, :2].reshape(-1, 128)
        rows = torch.nn.functional.pad(rows, (0, 0, 0, w.shape[0]))
    paired_path = (params['act_out0'] == 'silu' and params['in0_d0'] == 1
                   and params.get('out0_d3', 1) in (64, 128) and k % 2 == 0 and k <= 64)
    if paired_path:
        paired = weight.reshape(-1, 64, k).transpose(1, 2).reshape(-1, 128)
        # A row-wide 2**(e-6) grid is exact in both signed e1 and e2.
        # Round the residual on its own finer grid before dropping the third part.
        parts = split(paired, bits=6).reshape(-1, 3, 128)
        rows = parts[:, :2].reshape(-1, 128)
        rows = torch.nn.functional.pad(rows, (0, 0, 0, 3 * w.shape[0] - rows.shape[0]))
    # Hardswish samples one 1/32-wide bin in the symmetric [-4, 4] table.
    guard = torch.tensor([-3.96875, -1 / 64, 1 / 16384, 1 / 512, 2**-28, 1 / 32768, -2**-16, 2**-16, 0.5])[:, None].expand(-1, 128)
    if params["act_out0"] != "hardswish":
        guard[0] = 3.0
    controls = torch.tensor([-15.75, -31 / 512, 1 / 256, 1 / 32, -2**-126, 2**-12])[:, None].expand(-1, 128)
    if paired_path:
        controls = controls.clone()
        # Four midpoint samples over the 1/8-wide interval.
        controls[1] = -3 / 64
        controls[2] = 1 / 32
        controls[3] = 1 / 4
    if params['act_out0'] == 'silu' and params.get('out0_d3', 1) <= 16:
        controls = controls.clone()
        controls[1] = -1 / 16
        controls[2] = 1 / 4096
        controls[3] = 1 / 512
        controls[4] = -2**-126
    refine = torch.tensor([1 / 8192, 1 / 8, 1 / 4, 2.5e-6, 128, 6 if params.get('out0_d3', 1) > 8 else 12, 1, 1 / 2])[:, None].expand(-1, 128)
    return {"w": rows, "b": split(b), "neg": torch.cat((guard, controls, refine))}
