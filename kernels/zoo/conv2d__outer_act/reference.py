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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 56, 56], [200704, 3136, 56, 1], 0), module.op0_weight, None, [2, 2], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.batch_norm.default(_v(op0, [1, 128, 28, 28], [100352, 784, 28, 1], 0), module.op1_weight, module.op1_bias, module.op1_running_mean, module.op1_running_var, False, 0.1, 1e-05, True)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.relu_.default(_v(op1, [1, 128, 28, 28], [100352, 784, 28, 1], 0))
    op2 = _pick(r0, 0)  # step 0
    return {"out0": _out(op2, [1, 128, 28, 28])}
# ---- end of the frozen reference ----


def _old_fold(module, **params):
    """Build scalar coefficient panels and masks for the packed spatial taps."""
    if params['kh'] == 7:
        scale = module.op1_weight.detach().double() / torch.sqrt(module.op1_running_var.detach().double() + 1e-5)
        w = (module.op0_weight.detach().double().transpose(2, 3) * scale[:, None, None, None]).flatten(1).repeat_interleave(2, dim=1)
        panels = torch.nn.functional.pad(w, (0, -w.shape[1] % 128)).reshape(w.shape[0], -1, 128)
        bias = (module.op1_bias.detach().double() - module.op1_running_mean.detach().double() * scale)[:, None, None].expand(-1, 1, 128)
        def split(rows, residuals=2, bits=5):
            parts = []
            for _ in range(residuals):
                _, e = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
                step = torch.exp2(e.double() - bits)
                part = (rows / step).round().clamp(-(1 << bits), 1 << bits) * step
                parts.append(part)
                rows = rows - part
            return torch.stack((*parts, rows), dim=2).flatten(1, 2)
        masks = [torch.zeros(128)]
        for chunk in range(2):
            y = torch.arange(128) + chunk * 128
            for delta in range(-3, 4):
                masks.append(((y < params['in0_d2']) & (y + delta >= 0) & (y + delta < params['in0_d2'])).float())
        short = params['cin'] <= 64 or (params['cin'] <= 128 and params['stride'] == 2)
        coefficients = split(panels, 1, 6) if short else split(panels)
        return {'weights': torch.cat((split(bias), coefficients), dim=1).reshape(-1, 128), 'masks': torch.stack(masks)}
    width, height = params['in0_d3'], params['in0_d2']
    pack = 1
    chunks = (width + 127) // 128
    dense = pack > 1 and pack * width == 128
    scale = module.op1_weight.detach().double() / torch.sqrt(module.op1_running_var.detach().double() + 1e-5)
    w = module.op0_weight.detach().double().transpose(2, 3) * scale[:, None, None, None]
    indices = []
    masks = [w.new_zeros(128)]
    lanes = torch.arange(128)
    for chunk in range(chunks):
        x = lanes % width if chunks == 1 else lanes + 128 * chunk
        active = lanes < pack * width if chunks == 1 else x < width
        for ky in (-1, 0, 1):
            for kx in (-1, 0, 1):
                horizontal = active & (x + kx >= 0) & (x + kx < width)
                if pack > 1:
                    local = (lanes // width + ky >= 0) & (lanes // width + ky < pack)
                else:
                    local = (lanes + kx >= 0) & (lanes + kx < 128)
                spill = (pack > 1 and ky != 0) or (chunks == 2 and kx != 0)
                if dense:
                    local = torch.ones_like(horizontal)
                    spill = False
                keep = horizontal & local
                masks.append(keep.to(w.dtype))
                if chunk == 0:
                    indices.append(3 * (ky + 1) + kx + 1)
                if spill:
                    masks.append((horizontal & ~local).to(w.dtype))
                    if chunk == 0:
                        indices.append(indices[-1])
    taps = w.flatten(2)[:, :, indices].flatten(1)
    panels = torch.nn.functional.pad(taps, (0, -taps.shape[1] % 128))
    panels = panels.reshape(w.shape[0], -1, 128)
    bias = (module.op1_bias.detach().double() - module.op1_running_mean.detach().double() * scale)[:, None, None].expand(-1, 1, 128)

    def split(rows, residuals=2, bits=5):
        parts = []
        for _ in range(residuals):
            _, e = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(e.double() - bits)
            part = (rows / step).round().clamp(-(1 << bits), 1 << bits) * step
            parts.append(part)
            rows = rows - part
        return torch.stack((*parts, rows), dim=2).flatten(1, 2)

    # Short reductions need fewer residuals. Use the finer leading grid
    # so the second row starts with a smaller quantization residual.
    short = params['cin'] <= 64 or (params['cin'] <= 128 and params['stride'] == 2)
    if short:
        coefficients = split(panels, 1, 6)
    elif params['stride'] == 1:
        coefficients = torch.cat((split(panels[:, :2], 1, 6), split(panels[:, 2:])), dim=1)
    else:
        coefficients = split(panels)
    weights = torch.cat((split(bias), panels if dense else coefficients), dim=1)
    return {'weights': weights.reshape(-1, 128), 'masks': torch.stack(masks)}


def fold(module, **params):
    """Fold batch norm and lay out one output-channel vector per tap."""
    scale = module.op1_weight.detach().double() / torch.sqrt(module.op1_running_var.detach().double() + 1e-5)
    weight = module.op0_weight.detach().double() * scale[:, None, None, None]
    bias = module.op1_bias.detach().double() - module.op1_running_mean.detach().double() * scale
    cout = weight.shape[0]
    pad = (-cout) % 128
    weight = torch.nn.functional.pad(weight.permute(3, 1, 2, 0), (0, pad))
    weight = weight.reshape(-1, (cout + 127) // 128, 128).transpose(0, 1)
    bias = torch.nn.functional.pad(bias, (0, pad)).reshape(-1, 1, 128)

    def split(rows, bits):
        components = []
        for n in bits:
            _, exponent = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(exponent.double() - n)
            part = (rows / step).round() * step
            components.append(part)
            rows = rows - part
        return torch.stack((*components, rows), dim=2).flatten(1, 2)

    if params['stride'] == 2 and params['kh'] == 3 and params['in0_d2'] < 128:
        taps = weight.reshape(weight.shape[0], -1, 3, 128)
        high_only0 = taps[:, :, 0:1]
        center = split(taps[:, :, 1].contiguous(), (6,)).reshape(weight.shape[0], -1, 2, 128)
        coefficients = torch.cat((high_only0, center, taps[:, :, 2:3]), dim=2).flatten(1, 2)
    else:
        coefficients = split(weight, (6,))
    rows = torch.cat((split(bias, (5, 5)), coefficients), dim=1).reshape(-1, 128)
    return {'weights': torch.nn.functional.pad(rows, (0, 0, 1, 1))}
