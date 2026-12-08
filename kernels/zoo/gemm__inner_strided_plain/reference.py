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
    r0 = aten.linear.default(_v(ins[0], [1, 50, 768], [38400, 768, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    return {"out0": _out(op0, [1, 50, 768])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Align each weight dot with the stored input row boundaries."""
    k, n, m = (int(params[x]) for x in ("k", "n", "m"))
    width = int(params["in0_d3"])
    chunks = (k + (width - 1 if k % width else 0) + width - 1) // width
    weight = module.weight.detach().reshape(n, k)
    bias = module.bias.detach().reshape(n) if params["bias"] else weight.new_zeros(n)
    result = []
    for pair in range((n + 1) // 2):
        b = weight.new_zeros(128)
        for col in range(2):
            if 2 * pair + col < n:
                b[col * m:(col + 1) * m] = bias[2 * pair + col]
        result.append(b)
        for col in range(2):
            for row in range(m):
                offset = (row * k) % width
                aligned = weight.new_zeros(chunks * width)
                if 2 * pair + col < n:
                    aligned[offset:offset + k] = weight[2 * pair + col]
                block = aligned.reshape(chunks, width)
                result.extend(torch.nn.functional.pad(block, (0, 128 - width)).unbind())
    return {"w": torch.stack(result)}
    k, n = int(params["k"]), int(params["n"])
    if True:
        weight = module.weight.detach().reshape(n, k)
        bias = module.bias.detach().reshape(n) if params["bias"] else weight.new_zeros(n)
        data = torch.cat((bias[:, None], weight), dim=1)
        rows = torch.nn.functional.pad(data, (0, 0, 0, (-n) % 128))
        rows = rows.reshape(-1, 128, k + 1).transpose(1, 2)
        return {"w": torch.nn.functional.pad(rows.reshape(-1, 128), (0, 0, 0, 1))}
    scale = module.op1_lambda1.detach().reshape(n).double()
    weight = module.op0_weight.detach().reshape(n, k).double() * scale[:, None]
    bias = (module.op0_bias.detach().reshape(n).double() * scale
            if params["bias"] else weight.new_zeros(n))
    data = torch.cat((bias[:, None], weight), dim=1)
    rows = torch.nn.functional.pad(data, (0, 0, 0, (-n) % 128))
    rows = rows.reshape(-1, 128, k + 1).transpose(1, 2)
    exp = torch.frexp(rows.abs().amax(dim=-1, keepdim=True))[1]
    digits = torch.ldexp(rows.abs(), 12 - exp).round().long().clamp(max=4095)
    planes = [torch.ldexp(((digits >> shift) & 63) * rows.sign(), exp + shift - 12)
              for shift in (6, 0)]
    packed = torch.stack(planes, dim=2).reshape(-1, 128).float()
    # The final MAC prefetches one row past the last weight tile.
    return {"w": torch.nn.functional.pad(packed, (0, 0, 0, 1))}
