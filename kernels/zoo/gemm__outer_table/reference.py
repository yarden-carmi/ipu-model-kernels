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
    r0 = aten.linear.default(_v(ins[0], [1, 257, 384], [98688, 384, 1], 0), module.weight, module.bias)
    op0 = _pick(r0, 0)  # step 0
    r0 = aten.gelu.default(_v(op0, [1, 257, 1536], [394752, 1536, 1], 0))
    op1 = _pick(r0, 0)  # step 0
    return {"out0": _out(op1, [1, 257, 1536])}
# ---- end of the frozen reference ----


def fold(module, **params):
    n, k = int(params["n"]), int(params["k"])
    weight = module.weight.detach().reshape(n, k)
    bias = module.bias.detach().reshape(n) if params["bias"] else weight.new_zeros(n)
    weight = torch.nn.functional.pad(weight, (0, 0, 0, (-n) % 128))
    bias = torch.nn.functional.pad(bias, (0, (-n) % 128))
    if k <= 512 and k % 128 == 0:
        # Block the reduction by K residue, then by output tile and channel.
        blocks = 3 if k == 384 else 4
        w = weight.reshape(-1, 128, k // blocks, blocks).permute(0, 3, 1, 2)
        w = torch.nn.functional.pad(w, (0, 128 - k // blocks)).reshape(-1, 128)
        w = torch.nn.functional.pad(w, (0, 0, 0, ((n + 127) // 128) * (4 - blocks) * 128))
    else:
        w = weight.reshape(-1, 128, k).transpose(1, 2).contiguous().reshape(-1, 128)
        w = torch.nn.functional.pad(w, (0, 0, 0, ((n + 127) // 128) * max(0, 512 - k)))
    return {"w": w, "b": torch.cat((bias.reshape(-1, 128), torch.full((1, 128), -1.984375)))}
