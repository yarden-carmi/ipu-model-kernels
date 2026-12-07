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
    r0 = aten.conv2d.default(_v(ins[0], [1, 256, 16, 16], [65536, 256, 16, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 128, 16, 16], [32768, 256, 16, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.silu_.default(_v(op1, [1, 128, 16, 16], [32768, 256, 16, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 128, 16, 16])}
# ---- end of the frozen reference ----


def fold(module, **params):
    if hasattr(module, 'weight'):
        weight = module.weight.double()
        bias = getattr(module, 'bias', None)
        bias = bias.double() if bias is not None and params['bias'] else weight.new_zeros(weight.shape[0])
    else:
        weight = module.op0_weight.double()
        scale = module.op1_weight.double() * torch.rsqrt(module.op1_running_var.double() + 1e-5)
        bias = module.op1_bias.double() - module.op1_running_mean.double() * scale
        conv_bias = getattr(module, 'op0_bias', None)
        if conv_bias is not None and params['bias']:
            bias += conv_bias.double() * scale
        weight = weight * scale[:, None, None, None]
    cout, cin, kh, kw = weight.shape
    groups = params['groups']
    depthwise = groups == params['cin'] == cout
    if not depthwise and groups != 1:
        expanded = weight.new_zeros((cout, params['cin'], kh, kw))
        outputs = cout // groups
        for group in range(groups):
            expanded[group*outputs:(group+1)*outputs, group*cin:(group+1)*cin] = weight[group*outputs:(group+1)*outputs]
        weight = expanded
        cin = params['cin']
    blocks = (cout + 127) // 128
    padded = weight.new_zeros((blocks*128, cin, kh, kw))
    padded[:cout] = weight
    b = weight.new_zeros(blocks*128)
    b[:cout] = bias
    rows = []
    for block in range(blocks):
        rows.append(b[block*128:(block+1)*128].reshape(1, 128))
        rows.append(padded[block*128:(block+1)*128].permute(2, 3, 1, 0).reshape(-1, 128))
    rows = torch.cat(rows)
    _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
    step = torch.exp2(exp.double() - 6)
    high = (rows / step).round().clamp(-63, 63) * step
    compact = False
    if compact:
        count = 1 + kh*kw*cin
        parts = []
        for start in range(0, len(rows), count):
            parts.extend((high[start:start+1], rows[start:start+1]-high[start:start+1], rows[start+1:start+count]))
        return {'weights': torch.cat((*parts, rows.new_zeros((1,128)), rows.new_full((1,128), -3.96875)))}
    result = torch.stack((high, rows-high), dim=1).reshape(-1,128)
    if groups == 1 and cin == 256 and cout == 128:
        # Keep split precision for the bias and all but the first 64
        # input channels of each tap. Match the two loops in the kernel.
        parts = [result[:2]]
        for tap in range(kh * kw):
            pos = 1 + tap * cin
            parts.append(rows[pos:pos+128])
            parts.append(result[2*(pos+128):2*(pos+cin)])
        result = torch.cat(parts)
    if not depthwise and cin == 192 and params['in0_d3'] == 32:
        parts = []
        for block in range(blocks):
            start = block * (1 + kh * kw * cin)
            parts.append(result[2*start:2*start+2])
            for tap in range(kh * kw):
                pos = start + 1 + tap * cin
                parts.append(result[2*pos:2*(pos+128)])
                parts.append(rows[pos+128:pos+144])
                parts.append(result[2*(pos+144):2*(pos+cin)])
        result = torch.cat(parts)
    if not depthwise:
        result = torch.cat((result, result.new_zeros((1,128))))
    return {'weights': torch.cat((result, rows.new_full((1,128), -3.96875)))}
