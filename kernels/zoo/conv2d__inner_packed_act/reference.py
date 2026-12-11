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
    r0 = aten.conv2d.default(_v(ins[0], [1, 72, 56, 56], [225792, 3136, 56, 1], 0), module.op0_weight, None, [2, 2], [1, 1], [1, 1], 72)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 72, 28, 28], [56448, 784, 28, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 72, 28, 28], [56448, 784, 28, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 72, 28, 28])}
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
        # Stream [horizontal tap, vertical tap, input channel, output lane].
        order = (3, 2, 1, 0)
        rows.append(padded[block * 128:(block + 1) * 128].permute(*order).reshape(-1, 128))
    rows = torch.cat(rows)
    def digit(values):
        _, exp = torch.frexp(values.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 6)
        return (values / step).round().clamp(-63, 63) * step
    high = digit(rows)
    low = rows - high
    if (False and params['padding'] == 0 and params['stride'] == 1 and kh == kw == 3
            and params['in0_d2'] <= 128 and cout <= 64 and params['out0_d3'] % 2 == 0):
        def pairs(digits):
            taps = digits[1:, :64].reshape(kw, cin, kh, 64).permute(1, 0, 2, 3)
            taps = torch.cat((taps[:, [2, 1, 2]], taps[:, [0, 0, 1]]), dim=3)
            return torch.cat((digits[:1, :64].repeat(1, 2), taps.reshape(-1, 128)))
        packed = pairs(rows)
        _, exp = torch.frexp(packed.abs().amax(dim=-1, keepdim=True))
        _, own = torch.frexp(packed.abs())
        step = torch.exp2(torch.maximum(own, exp - 6).double() - 5)
        limit = torch.exp2(exp.double() - 5) * 31
        leading = ((packed / step).round() * step).clamp(-limit, limit)
        result = torch.stack((leading, packed - leading), dim=1).reshape(-1, 128)
    elif (False and params['padding'] == 0 and kh == kw == 3 and params['in0_d2'] <= 128
            and cout <= 64 and cin >= 4 and cin % 2 == 0):
        hi = high[1:].reshape(-1, 3, 128)
        lo = low[1:].reshape(-1, 3, 128)
        result = torch.stack((hi[:, :2, :64].reshape(-1, 128),
                              lo[:, :2, :64].reshape(-1, 128),
                              hi[:, 2], lo[:, 2]), dim=1).reshape(-1, 128)
        result = torch.cat((high[:1], low[:1], result,
                            result.new_zeros((2 * kw * cin, 128))))
    else:
        result = torch.stack((high, low), dim=1).reshape(-1, 128)
    # The pipelined load may look two rows beyond the final coefficient.
    result = torch.cat((result, result.new_zeros((3, 128))))
    return {'weights': result}


def _unused_fold(module, **p):
    weight = module.weight.detach().double()
    co, ci, kh, kw = weight.shape
    bias = getattr(module, 'bias', None) if p['bias'] else None
    if bias is None:
        bias = weight.new_zeros(co)
    ow = p['out0_d3']
    fast = (p['stride'] == 1 and kh <= 3 and kw <= 3 and ow % 16 == 0
            and ow <= 256 and ci <= 4 and p['out0_d2'] % 2 == 0)
    rows = [weight.new_zeros((1, 128))]
    for c in range(co):
        rows.append(bias[c].expand(1, 128))
        if fast:
            for b in range((2 * ow + 127) // 128):
                for slot in range(2):
                    lo = max(b * 128, slot * ow)
                    hi = min((b + 1) * 128, (slot + 1) * ow)
                    if lo >= hi:
                        continue
                    plane = weight.new_zeros((ci, kh, kw, 128))
                    plane[..., lo - b * 128:hi - b * 128] = weight[c, ..., None]
                    rows.append(plane.reshape(-1, 128))
        else:
            plane = weight.new_zeros((ci, kh, 16, 128))
            for phase in range(16):
                start = phase + 3 - p['padding']
                plane[:, :, phase, start:start + kw] = weight[c]
            rows.append(plane.reshape(-1, 128))
    rows = torch.cat(rows)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    hi = (rows / step).round().clamp(-63, 63) * step
    return {'weights': torch.cat((rows[:1], torch.stack((hi[1:], rows[1:] - hi[1:]), dim=1).reshape(-1, 128)))}
