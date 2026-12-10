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
    r0 = aten.add.Tensor(_v(ins[0], [1, 6, 32, 32], [6144, 1024, 32, 1], 0), module.op0_const0)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 6, 32, 32])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, c, h, w = (params[f"in0_d{i}"] for i in range(4))
    t = module.op0_const0
    try:
        operand = torch.broadcast_to(t, (n, c, h, w))
    except Exception:
        operand = torch.broadcast_to(t.reshape(h, w), (n, c, h, w))
    operand = operand.contiguous()
    # Physical layout: lanes=2 (h along lanes, chunked by 128), rows=[0,1,3]
    # (n, c, w-group), pack=min(2, max(1, 128//h)) w items per row.
    pack = min(2, max(1, 128 // h))
    groups = (w + pack - 1) // pack
    chunks = (h * pack + 127) // 128
    rows = n * c * groups * chunks
    out = torch.zeros((rows, 128), dtype=operand.dtype)
    r = 0
    for ni in range(n):
        for ci in range(c):
            for g in range(groups):
                for ch in range(chunks):
                    for p in range(pack):
                        wi = g * pack + p
                        if wi >= w:
                            continue
                        lo = ch * 128
                        # lanes for this item: p*h .. p*h+(h segment in this chunk)
                        base = p * h
                        seg_lo = lo - base
                        if seg_lo < 0:
                            seg_lo = 0
                        seg_hi = min(h, lo + 128 - base)
                        if seg_hi <= seg_lo:
                            continue
                        dst0 = base + seg_lo - lo + lo  # = base+seg_lo within chunk row when chunk offset applied below
                        # physical lane = ch*128 - (chunk start in packed coords) + p*h + seg
                        # packed coord = p*h+seg; lane within row = packed coord - ch*128
                        src = operand[ni, ci, seg_lo:seg_hi, wi]
                        d0 = p * h + seg_lo - ch * 128
                        out[r, d0:d0 + src.numel()] = src
                    r += 1
    return {"operand": out.contiguous()}
