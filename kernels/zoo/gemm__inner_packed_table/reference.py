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
    r0 = aten.view.default(_v(ins[0], [1, 1, 768], [768, 768, 1], 0), [-1, 768])
    r1 = aten.addmm.default(module.bias, _l(r0, 0, [1, 768], [768, 1], 0), module.weight)
    r2 = aten.view.default(_l(r1, 0, [1, 3072], [3072, 1], 0), [1, 1, 3072])
    op0 = _pick(r2, 0)  # step 0
    r0 = aten.mul.Tensor(_v(op0, [1, 1, 3072], [3072, 3072, 1], 0), 0.5)
    r1 = aten.pow.Tensor_Scalar(_v(op0, [1, 1, 3072], [3072, 3072, 1], 0), 3.0)
    r2 = aten.mul.Tensor(_l(r1, 0, [1, 1, 3072], [3072, 3072, 1], 0), 0.044715)
    r3 = aten.add.Tensor(_v(op0, [1, 1, 3072], [3072, 3072, 1], 0), _l(r2, 0, [1, 1, 3072], [3072, 3072, 1], 0))
    r4 = aten.mul.Tensor(_l(r3, 0, [1, 1, 3072], [3072, 3072, 1], 0), 0.7978845608028654)
    r5 = aten.tanh.default(_l(r4, 0, [1, 1, 3072], [3072, 3072, 1], 0))
    r6 = aten.add.Tensor(_l(r5, 0, [1, 1, 3072], [3072, 3072, 1], 0), 1.0)
    r7 = aten.mul.Tensor(_l(r0, 0, [1, 1, 3072], [3072, 3072, 1], 0), _l(r6, 0, [1, 1, 3072], [3072, 3072, 1], 0))
    op1 = _pick(r7, 0)  # step 0
    return {"out0": _out(op1, [1, 1, 3072])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = params["n"], params["k"]
    w = module.weight.double().reshape(k, n).transpose(0, 1)
    b = module.bias.double().reshape(n, 1) if params["bias"] else w.new_zeros(n, 1)
    rows = torch.nn.functional.pad(torch.cat((b, w), dim=1), (0, 0, 0, (-n) % 128))
    rows = rows.reshape(-1, 128, k + 1).transpose(1, 2)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.ldexp(torch.ones_like(rows[..., :1]), exp - 5)
    hi = (rows / step).round() * step
    digits = torch.stack((hi, rows - hi), dim=2).reshape(-1, 128)
    lower = -3 if params['act_out0'] in ('hardswish', 'hardsigmoid') else -15.75
    offsets = [0, 0, 0] if params['act_out0'] in ('gelu', 'gelu_tanh') else [-31 / 512, 1 / 256, 1 / 32]
    return {"w": torch.nn.functional.pad(digits, (0, 0, 0, 1)),
            "neg": torch.tensor([lower, *offsets])[:, None].expand(-1, 128)}
    n, k = params["n"], params["k"]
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
    def split(x):
        _, e = torch.frexp(x.abs().amax(dim=1, keepdim=True))
        step = torch.ldexp(torch.ones_like(x), e - 5)
        h = (x / step).round() * step
        rem = x - h
        _, e2 = torch.frexp(rem.abs().amax(dim=1, keepdim=True))
        step2 = torch.ldexp(torch.ones_like(rem), e2 - 5)
        h2 = (rem / step2).round() * step2
        return torch.stack((h, h2, rem - h2), dim=1).reshape(-1, 128)
    # The high part is already rounded on the five-mantissa-bit grid.
    # Keep it separate for the residual path, and use unsplit rows for e1.
    rows = torch.cat((split(w).reshape(-1, 3, 128)[:, :2, :].reshape(-1, 128), w.repeat_interleave(2, dim=0)))
    # Center two samples over one bin of the symmetric range-exp-2 LUT.
    guard = torch.tensor([-3.96875, -0.0302734375, 0.001953125, 0.03125, 0, 0, -2**-16, 2**-16, 0.5])[:, None].expand(-1, 128)
    if params["act_out0"] != "hardswish":
        guard[0] = 3.0
    start = (-3 if params['act_out0'] == 'hardsigmoid' else -1) / 128
    controls = torch.tensor([start, 1 / 64, 1 / 2, 1 / 2])[:, None].expand(-1, 128)
    guard[6] = -1 / 128
    guard[7] = -1 / 64
    refine = torch.tensor([-3.5, -3/256, 1/128, 1/4, 1/32, 2**20, 43/256, 1, 1/2])[:, None].expand(-1, 128)
    return {"w": torch.cat((rows, split(w))), "b": split(b), "neg": torch.cat((guard, controls, torch.ones(1, 128), torch.full((1, 128), -3.), torch.full((1, 128), 2 / 1024), torch.full((1, 128), 1 / 6), refine, torch.tensor([-15.75, -7/128, 1/64, 1/8])[:, None].expand(-1, 128)))}
