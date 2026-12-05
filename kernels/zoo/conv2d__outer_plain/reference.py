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
    r0 = aten.conv2d.default(_v(ins[0], [1, 64, 128, 128], [1048576, 16384, 128, 1], 0), module.weight, module.bias, [1, 1], [1, 1])
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 32, 128, 128])}
# ---- end of the frozen reference ----


def fold(module, **params):
    weight = module.weight.detach()
    channels = weight.shape[0]
    bias = module.bias.detach() if params["bias"] else weight.new_zeros(channels)
    rows = [bias.reshape(channels, 1).expand(-1, 128)]
    left, center, right = weight.unbind(-1)
    share = (params['in0_d2'] == params['out0_d2'] == 128
            and params['in0_d3'] == params['out0_d3'] and params['in0_d3'] % 2 == 0
            and weight.shape[1] <= 168)
    if share:
        n = min(22, weight.shape[1])
        common = center[:, -n:]
        l, r = left[:, -n:], right[:, -n:]

        # Choose the center and the two folded side coefficients together:
        # the effective side weights after reconstruction are dl-c and dr-c.
        def scale(t):
            return torch.floor(torch.log2(t.abs().amax((1, 2), keepdim=True).clamp_min(1e-30)))

        def quant(t, e):
            step = torch.exp2(torch.maximum(torch.floor(torch.log2(t.abs().clamp_min(1e-30))), e - 2) - 5)
            return t.sign() * (torch.floor(t.abs() / step + 0.5) * step).minimum(torch.exp2(e) * (63 / 32))

        import itertools
        scales = scale(common), scale(l + common), scale(r + common)
        best_row = torch.full_like(scales[0], float('inf'))
        c0, l0, r0 = common, l + common, r + common
        ec, el, er = scales
        for offsets in itertools.product((0, -1), repeat=3):
            sc, sl, sr = (s + d for s, d in zip(scales, offsets))
            step = torch.exp2(torch.maximum(torch.floor(torch.log2(common.abs().clamp_min(1e-30))), sc - 2) - 5)
            best = torch.full_like(common, float('inf'))
            cs, ls, rs = c0, l0, r0
            for delta in (0, -0.52, 0.52, -1.04, 1.04):
                c = quant(common + step * delta, sc)
                dl, dr = quant(l + c, sl), quant(r + c, sr)
                error = 2 * (c - common).square() + (dl - c - l).square() + (dr - c - r).square()
                take = error < best
                best = torch.minimum(best, error)
                cs, ls, rs = (torch.where(take, a, b) for a, b in ((c, cs), (dl, ls), (dr, rs)))
            error = best.sum((1, 2), keepdim=True)
            take = error < best_row
            best_row = torch.minimum(error, best_row)
            c0, l0, r0, ec, el, er = (torch.where(take, a, b) for a, b in
                zip((cs, ls, rs, sc, sl, sr), (c0, l0, r0, ec, el, er)))
        special = {id(t): e for t, e in ((c0, ec), (l0, el), (r0, er))}
        banks = [c0, left, center[:, :-n], right[:, :-n], r0,
                 left[:, :-n], l0, center[:, :-n], right]
    else:
        special = {}
        banks = [left, center, right]
    for bank in banks:
        if bank.shape[1] == 0:
            continue
        for panel in bank.split(42, dim=1):
            taps = panel.reshape(channels, -1)
            padded = torch.nn.functional.pad(taps, (0, 128 - taps.shape[1]))
            if id(bank) in special:
                # The final lane is never multiplied; it pins the row scale.
                padded[:, -1] = torch.exp2(special[id(bank)].reshape(-1))
            elif share:
                v = taps.unsqueeze(-1)
                e = scale(v)
                coarse, fine = quant(v, e), quant(v, e - 1)
                better = (fine - v).square().sum(1, keepdim=True) < (coarse - v).square().sum(1, keepdim=True)
                padded[:, :taps.shape[1]] = torch.where(better, fine, coarse).squeeze(-1)
                padded[:, -1] = torch.exp2(torch.where(better, e - 1, e).reshape(-1))
            rows.append(padded)
    h = params["in0_d2"]
    edge = weight.new_zeros((1, 128))
    edge[:, :h - 1] = 1
    if share:
        direct = [rows[0]]
        for bank in (left, center, right):
            for panel in bank.split(42, dim=1):
                taps = panel.reshape(channels, -1)
                direct.append(torch.nn.functional.pad(taps, (0, 128 - taps.shape[1])))
        return {"weights": torch.cat((torch.stack(rows, dim=1).reshape(-1, 128),
                                       torch.stack(direct, dim=1).reshape(-1, 128), edge))}
    rows = torch.cat((torch.stack(rows, dim=1).reshape(-1, 128), edge))
    return {"weights": rows}
