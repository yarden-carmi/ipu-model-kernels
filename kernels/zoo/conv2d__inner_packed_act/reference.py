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
    r0 = aten.relu_.default(_v(op0, [1, 64, 112, 112], [802816, 12544, 112, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 64, 112, 112])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Build scalar coefficient panels and masks for the packed spatial taps."""
    width, height = params['in0_d3'], params['in0_d2']
    pack = max(1, 128 // width)
    if height % pack:
        pack = 1
    chunks = (width + 127) // 128
    dense = pack > 1 and pack * width == 128 and width % 16 == 0
    w = module.weight.detach().double()
    wide_pack = width == 112 and w.shape[1] == 64 and height % 8 == 0 and height <= 120 and w.shape[0] <= 85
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
    if pack > 1 and not dense:
        order = [0, 2, 4, 1, 3, 5, 6, 7, 8, 9, 11, 13, 10, 12, 14]
        indices = [indices[i] for i in order]
        masks = [masks[0], *(masks[i + 1] for i in order)]
        indices = [indices[i] for i in (0, 1, 2, 6, 7, 8, 9, 10, 11)]
    taps = w.flatten(2)[:, :, indices].flatten(1)
    if pack == chunks == 1 and w.shape[1] <= 126:
        # Each panel spans whole input channels: 14 channels × 9 taps.
        panels = torch.nn.functional.pad(taps, (0, -taps.shape[1] % 126))
        panels = torch.nn.functional.pad(panels.reshape(w.shape[0], -1, 126), (0, 2))
    else:
        panels = torch.nn.functional.pad(taps, (0, -taps.shape[1] % 128))
        panels = panels.reshape(w.shape[0], -1, 128)
    bias = module.bias.double()[:, None, None].expand(-1, 1, 128)

    def split(rows, high_precision=False, wide_e1=False):
        parts = []
        for _ in range(1):
            _, e = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))
            step = torch.exp2(e.double() - 5)
            part = (rows / step).round().clamp(-32, 32) * step
            if wide_e1:
                # One E1 row supports a uniform 1/64 grid at its scale.
                # Round directly on that grid except for the two off-center
                # horizontal taps on the middle row, which retain residuals.
                pos = torch.arange(128, device=rows.device) % 9
                skip = ((pos != 3) & (pos != 5)).reshape(1, 1, 128)
                quantum = step / 4
                high = (rows / quantum).round().clamp(-127, 127) * quantum
                part = torch.where(skip, high, part.clamp(-31 * step, 31 * step))
            if high_precision:
                pos = torch.arange(128, device=rows.device) % 9
                skip = ((pos == 0) | (pos == 1) | (pos == 6) | (pos == 7)).reshape(1, 1, 128)
                if width > 64:
                    skip = torch.ones_like(skip)
                _, re = torch.frexp(rows.abs())
                scale = e - 1
                exponent = torch.maximum(re - 1, scale - 2)
                quantum = torch.exp2(exponent.double() - 5)
                high = rows.sign() * torch.floor(rows.abs() / quantum + 0.5) * quantum
                high = high.clamp(-1.96875 * torch.exp2(scale.double()), 1.96875 * torch.exp2(scale.double()))
                if width > 64:
                    # Keep rounded main coefficients from raising the panel scale.
                    part = part.clamp(-31 * step, 31 * step)
                part = torch.where(skip, high, part)
            parts.append(part)
            rows = rows - part
            if wide_e1:
                rows = rows.masked_fill(skip, 0)
            if high_precision and width > 64:
                rows = rows.masked_fill(skip, 0)
        return torch.stack((*parts, rows), dim=2).flatten(1, 2)

    weights = torch.cat((split(bias), panels if dense else split(
        panels, wide_e1=pack == chunks == 1 and width > 64 and w.shape[1] <= 126)), dim=1)
    if pack == chunks == 1 and w.shape[1] <= 126:
        weights = weights.reshape(-1, 128)
        fast_panels = split(panels, True)
        if wide_pack:
            fast_panels = fast_panels[:, ::2]
            fast_bias = bias
        else:
            fast_bias = split(bias)
        fast_weights = torch.cat((fast_bias, fast_panels), dim=1)
        weights = torch.cat((weights, fast_weights.reshape(-1, 128)), dim=0)
    if wide_pack:
        masks[0][0] = 2.0 ** -125  # Cancel the NX8 all-zero-row floor on unpack.
        for phase in range(7):
            seam = 112 - 16 * phase
            bits = [255] * 128
            bits[-1] = 31  # Unused mask slot; fixes the NX8 row exponent at zero.
            for slot, lane in ((1, seam), (2, seam - 1)):
                bits[slot * 16 + lane // 8] ^= 1 << (lane % 8)
            masks.append(w.new_tensor([
                (-1 if b & 128 else 1) * (
                    (b & 31) / 128 if (b >> 5) & 3 == 3
                    else (1 + (b & 31) / 32) * 2.0 ** (-((b >> 5) & 3)))
                for b in bits
            ]))
    return {'weights': weights.reshape(-1, 128), 'masks': torch.stack(masks)}
