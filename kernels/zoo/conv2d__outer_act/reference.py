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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op0_weight, None, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 64, 56, 56], [200704, 3136, 56, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 64, 56, 56])}
# ---- end of the frozen reference ----


def _fast_weights(weight, bias, native_pair=False):
        co, ci, _, _ = weight.shape
        padded_bias = weight.new_zeros((1, 128))
        padded_bias[0, :co] = bias
        rows = [padded_bias]
        for y in (-1, 0, 1):
            for x in (-1, 0, 1):
                taps = [(dy + 1, dx + 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1)
                        if (not y or dy != y) and (not x or dx != x)]
                if native_pair and y == x == 0:
                    taps = [(0,0),(1,0),(0,1),(0,2),(2,0),(2,1),(1,2),(2,2),(1,1)]
                for i in range(0, len(taps), 2):
                    block = weight.new_zeros((co, 128))
                    for half, (dy, dx) in enumerate(taps[i:i + 2]):
                        block[:, 64 * half:64 * half + ci] = weight[:, :, dy, dx]
                    rows.append(block)
        rows.append(weight.new_zeros((1, 128)))
        return {"weights": torch.cat(rows)}


def _choose_output_scale(weight):
    # Search two-digit inverse scales for the three native e2 pairs.
    factors = torch.arange(512, 1024, dtype=weight.dtype, device=weight.device) / 1024
    sides = torch.stack([weight[:, :, y, x] for y, x in [(0,1),(0,2),(2,0),(2,1),(1,2),(2,2)]], dim=1)
    sides = sides.reshape(weight.shape[0], 3, 128)
    scaled = sides.unsqueeze(0) / factors[:, None, None, None]
    _, exponent = torch.frexp(scaled.abs().amax(dim=-1, keepdim=True))
    _, element = torch.frexp(scaled.abs())
    grid = torch.exp2(torch.maximum(exponent - 3, element - 1) - 5)
    enc = ((scaled.abs() / grid + .5).floor() * grid).minimum(torch.exp2(exponent - 1) * (2 - 1 / 32)).copysign(scaled)
    delta = (enc * factors[:, None, None, None] - sides).reshape(-1, weight.shape[0], 6, 64)
    # Penalize both coefficient error and drift on spatially constant inputs.
    error = delta.square().sum(dim=(2, 3)) + delta.sum(dim=-1).square().sum(dim=-1) / 8
    return factors[error.argmin(dim=0)]

def fold(module, **params):
    if hasattr(module, "weight"):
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
    if (params["cin"] <= 64 and params["cout"] <= 128
            and params["groups"] == 1 and params["stride"] == 1
            and params["kh"] == params["kw"] == 3 and params["padding"] == 1):
        interleaved = params["h"] > 32 and (params["cout"] <= 8 or params["cin"] == 64)
        scaled = interleaved and params['cin'] == params['cout'] == 64 and params['h'] > 2 and params['w'] > 2
        result = _fast_weights(weight, bias, scaled)
        if interleaved or (params["h"] > 32 and params["cin"] <= 64):
            rows = result["weights"][:-1]
            if interleaved:
                rows = rows.double()
            _, exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exp.double() - 6)
            high = (rows / step).round().clamp(-63, 63) * step
            residual = rows - high
            if interleaved and params['cin'] == params['cout'] == 64:
                # Match the assembly's single-MULT pair in each boundary block.
                # Let the native format round these rows rather than rounding twice.
                start = 1
                for y in (-1, 0, 1):
                    for x in (-1, 0, 1):
                        taps = (2 if y else 3) * (2 if x else 3)
                        index = start + (2 if taps >= 6 else 1) * 64
                        high[index:index + 64] = rows[index:index + 64]
                        residual[index:index + 64] = 0
                        if y and not x:
                            native = slice(start, start + 64)
                            values = rows[native]
                            scale_exp = exp[native] - 1
                            _, elem_exp = torch.frexp(values.abs())
                            grid = torch.exp2(torch.maximum(scale_exp - 2, elem_exp - 1).double() - 5)
                            limit = torch.exp2(scale_exp.double()) * (2 - 1 / 32)
                            rounded = ((values.abs() / grid + .5).floor() * grid).clamp(max=limit).copysign(values)
                            high[native] = values
                            residual[native] = values - rounded
                        if y == x == 0:
                            last = slice(start + 4 * 64, start + 5 * 64)
                            # Use the native e1 row directly, or recover finer
                            # precision in e2 with a second residual row.
                            extra = slice(start + 64, start + 128)
                            values = rows[extra]
                            scale_exp = exp[extra] - 1
                            _, elem_exp = torch.frexp(values.abs())
                            grid = torch.exp2(torch.maximum(scale_exp - 2, elem_exp - 1).double() - 5)
                            limit = torch.exp2(scale_exp.double()) * (2 - 1 / 32)
                            rounded = ((values.abs() / grid + .5).floor() * grid).clamp(max=limit).copysign(values)
                            high[extra] = values
                            residual[extra] = values - rounded
                        start += ((taps + 1) // 2) * 64
            low = residual
            scale = rows.new_zeros((1, 128))
            if interleaved and params['cin'] == params['cout'] == 64:
                # The unpaired interior tap has room for both digits. Amplify
                # the residual for quantization and undo that in the staged input.
                high[last, 64:] = low[last, :64] * 32
                scale[0, 0] = 1 / 32
            digits = (torch.stack((high, low), dim=1).reshape(-1, 128),) if interleaved else (high, low)
            result["weights"] = torch.cat((*digits, scale))
            if scaled:
                # Only the e2 interior uses the rescaled weights. Keep the
                # original boundary blocks and e1 interior in their own rows.
                undo = _choose_output_scale(weight)
                sw = weight / undo[:, None, None, None]
                sb = bias / undo
                packed = _fast_weights(sw, sb, True)["weights"]
                co = weight.shape[0]
                mid = packed[1 + 10 * co:1 + 15 * co]
                block = torch.cat((packed[:1], mid))
                _, e = torch.frexp(block.abs().amax(dim=-1, keepdim=True))
                g = torch.exp2(e.double() - 6)
                hi = (block / g).round().clamp(-63, 63) * g
                lo = block - hi
                # Keep the interleaved row offsets, but skip these three residuals.
                hi[65:257] = block[65:257]
                lo[65:257] = 0
                hi[-64:, 64:] = lo[-64:, :64] * 32
                pairs = torch.stack((hi[:-64], lo[:-64]), dim=1).reshape(-1, 128)
                inverse_hi = (undo * 64).round().clamp(max=63) / 64
                inverse = torch.nn.functional.pad(torch.stack((inverse_hi, undo - inverse_hi)), (0, 64))
                result["weights"] = torch.cat((result["weights"], pairs, hi[-64:], inverse))
        return result
    cout, cin, kh, kw = weight.shape
    groups = params["groups"]
    total_cin = params["cin"]
    depthwise = groups == total_cin == cout
    if not depthwise and groups != 1:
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
        rows.append(padded[block * 128:(block + 1) * 128].permute(2, 3, 1, 0).reshape(-1, 128))
    rows = torch.cat(rows)
    def digit(values):
        _, exp = torch.frexp(values.abs().amax(dim=-1, keepdim=True))
        step = torch.exp2(exp.double() - 6)
        return (values / step).round().clamp(-63, 63) * step
    high = digit(rows)
    if (cin == 64 and cout % 128 == 0 and groups == 1 and params['stride'] == 2
            and kh == kw == 3 and params['padding'] == 1):
        block_rows = 1 + kh * kw * cin
        for start in range(0, len(rows), block_rows):
            for tap in range(kh * kw):
                # Match the contiguous eight-channel residual loop. The rest
                # of the tap uses the format's native weight quantization.
                first = start + 1 + tap * cin
                native = slice(first + 8, first + cin)
                high[native] = rows[native]
    if (cin == 128 and cout % 128 == 0 and groups == 1 and params['stride'] == 1
            and kh == kw == 3 and params['padding'] == 1):
        block_rows = 1 + kh * kw * cin
        compact = []
        for start in range(0, len(rows), block_rows):
            compact.extend((high[start:start + 1], rows[start:start + 1] - high[start:start + 1],
                            rows[start + 1:start + block_rows]))
        return {'weights': torch.cat((*compact, rows.new_zeros((1, 128))))}
    result = torch.stack((high, rows - high), dim=1).reshape(-1, 128)
    if not depthwise:
        result = torch.cat((result, result.new_zeros((1, 128))))
    return {'weights': result}
