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
    r0 = aten.conv2d.default(_v(ins[0], [1, 88, 28, 28], [68992, 784, 28, 1], 0), module.op0_weight, None, [1, 1], [1, 1], [1, 1], 88)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 88, 28, 28], [68992, 784, 28, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 88, 28, 28], [68992, 784, 28, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 88, 28, 28])}
# ---- end of the frozen reference ----


def fold(module, **params):
    if hasattr(module, "op0_const0"):
        weight = module.op0_const0
        bias = getattr(module, "op0_const1", None) if params["bias"] else None
        if bias is None:
            bias = weight.new_zeros(weight.shape[0])
    elif hasattr(module, "weight"):
        weight = module.weight
        bias = module.bias if params["bias"] else weight.new_zeros(weight.shape[0])
    else:
        weight = module.op0_weight.double()
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, "op0_bias", None)
        if params["bias"] and conv_bias is not None:
            bias = bias + conv_bias.double() * scale
        weight = weight * scale[:, None, None, None]
    cout, cin, kh, kw = weight.shape
    groups = params["groups"]
    total_cin = params["cin"]
    def digit(values):
        _, exp = torch.frexp(values.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 6)
        return (values / step).round().clamp(-63, 63) * step

    if groups == 1 and total_cin <= 128 and cout <= 128 and kh == kw == 3:
        rows = weight.new_zeros((1 + cout * 9, 128))
        rows[0, :cout] = bias
        rows[1:, :cin] = weight.permute(0, 2, 3, 1).reshape(-1, cin)
        high = digit(rows)
        result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
        count = 3 + ((cout + 127) // 128) * (2 + 2 * kh * kw * max(total_cin, cout))
        return {'weights': torch.cat((result, result.new_zeros((count - len(result), 128))))}

    if total_cin == groups == cout <= 128 and kh == kw == 3:
        rows = weight.new_zeros((10, 128))
        rows[0, :cout] = bias
        rows[1:, :cout] = weight[:, 0].reshape(cout, 9).T
        high = digit(rows)
        result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
        count = 3 + ((cout + 127) // 128) * (2 + 2 * kh * kw * max(total_cin, cout))
        return {'weights': torch.cat((result, result.new_zeros((count - len(result), 128))))}

    if (total_cin == groups == cout <= 128 and 65 <= params['in0_d2'] <= 128
            and params['in0_d2'] % 2 == params['in0_d3'] % 2 == 0
            and kh == kw == 3 and params['padding'] == 1 and params['stride'] == 2):
        b = weight.new_zeros((1, 128))
        b[0, :cout] = bias
        high = digit(b)
        windows = weight.new_zeros((cout, 3, 128))
        for phase in range(3):
            for tap in range(3):
                start = 32 * tap + 2 + 6 * phase
                windows[:, phase, start:start + 3] = weight[:, 0, :, tap]
        lead = digit(windows)
        rows = torch.stack((lead, windows - lead), dim=2).reshape(-1, 128)
        # These constants quantize to the byte patterns consumed by LD.MASK.
        raw = torch.zeros((8, 16), dtype=torch.int64)
        raw[0] = 255
        for tap in range(3):
            raw[tap + 1, 4 * tap:4 * tap + 4] = 255
        raw = raw.flatten()
        masks = [torch.where(raw == 255, -fraction, 1.0)
                 for fraction in (63 / 64, 31 / 128)]
        return {'weights': torch.cat((high, b - high, torch.stack(masks).to(b), rows,
                                      b.new_zeros((12 * cout + 1, 128))))}

    if groups != 1:
        expanded = weight.new_zeros((cout, total_cin, kh, kw))
        outputs = cout // groups
        for group in range(groups):
            expanded[group * outputs:(group + 1) * outputs, group * cin:(group + 1) * cin] = weight[group * outputs:(group + 1) * outputs]
        weight = expanded
        cin = total_cin
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks * 128, cin, kh, kw))
    padded[:cout] = weight
    b = weight.new_zeros(blocks * 128)
    b[:cout] = bias
    rows = []
    for block in range(blocks):
        rows.append(b[block * 128:(block + 1) * 128].reshape(1, 128))
        # Stream [horizontal tap, input channel, vertical tap, output lane].
        order = (3, 1, 2, 0)
        rows.append(padded[block * 128:(block + 1) * 128].permute(*order).reshape(-1, 128))
    rows = torch.cat(rows)
    high = digit(rows)
    result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    # The pipelined load may look two rows beyond the final coefficient.
    result = torch.cat((result, result.new_zeros((3, 128))))
    return {'weights': result}
