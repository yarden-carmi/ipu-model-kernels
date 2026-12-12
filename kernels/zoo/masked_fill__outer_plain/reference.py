# ---- frozen reference (stage 1): do not change ----
"""The call's reference: the model's own operation, written by the harness (spec §4.9 Two stages).
Each operation is the model's own ATen call with its recorded arguments; an input is read through its
recorded view with torch.as_strided."""
import torch

def _v(t, shape, stride, offset):
    """A tensor read through its recorded view (shape, stride, offset on its storage)."""
    if not stride:
        return t.reshape(shape)
    n = 1
    for d in shape:
        n *= int(d)
    top = int(offset) + sum((int(d) - 1) * int(s) for d, s in zip(shape, stride)) if n else -1
    if top >= t.numel() and n == t.numel():
        # the view reaches past the stored tensor, which holds exactly the elements it reads (a slice of a larger
        # storage the capture copied alone: a decode step's row of the key/value cache): in the view's own order
        return t.reshape(tuple(shape))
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


def _fl(t):
    """A tensor a floating-point operation reads, as FP32 when it is boolean or integer."""
    return t if t.is_floating_point() else t.float()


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


# the replacement's recorded code (§4.6), the operation of op0
def forward(module, x0, x1):
    import torch
    w = x0.contiguous().view(torch.int32)
    m = -x1.to(torch.int32)
    return (w ^ ((w ^ -8388609) & m)).view(torch.float32)


# how the model run calls it (§4.6, pathcheck.call_candidate)
import math
import types

CALL = '__call__'
BINARY = ('add', 'sub', 'mul', 'div', 'max', 'min')


def _upsample_size(call: Any) -> tuple[int, int] | None:
    """An upsample's output (h, w) from its ATen call: its `output_size`, else its input's size times its scale
    factors (rounded down, as ATen does)."""
    import torch
    if not isinstance(call, (list, tuple)) or not call or not isinstance(call[0], torch.Tensor) or call[0].dim() < 2:
        return None
    if len(call) > 1 and isinstance(call[1], (list, tuple)) and len(call[1]) == 2:
        return int(call[1][0]), int(call[1][1])
    h, w = call[0].shape[-2:]
    for v in call[2:]:
        if isinstance(v, (list, tuple)) and len(v) == 2 and all(isinstance(x, (int, float)) for x in v):
            return int(math.floor(h * v[0])), int(math.floor(w * v[1]))
    return None


def call_candidate(forward: Any, op: str, inputs: list[Any], consts: dict[str, Any], call: Any = None) -> Any:
    """`forward(module, *inputs)` as §4.6 calls it (``call(forward, *a)`` makes the call): an upsample's code once
    per image of a batch (``[channels, h, w]``, its output size as `module.size`), stacked; an embedding's ids as
    `[tokens]`; an elementwise operation's number operand among the inputs, as a 0-d tensor (v3.29)."""
    import types

    import torch
    call = call or (lambda f, *a: f(*a))
    consts = dict(consts)
    args = consts.pop(CALL, None)
    inputs = list(inputs)
    # the model run gives the code the check's shapes (§4.6, v3.29)
    if op == "embedding" and inputs:
        inputs[0] = inputs[0].reshape(-1)                       # the ids as `[tokens]`, whatever the batch shape
    if op in BINARY and isinstance(args, (list, tuple)) and len(inputs) == 1 and len(args) >= 2:
        two = list(args[:2])                                    # a number operand, in its place, as a 0-d tensor
        if sum(isinstance(a, torch.Tensor) for a in two) == 1 and \
                all(isinstance(a, torch.Tensor) or (isinstance(a, (int, float)) and not isinstance(a, bool))
                    for a in two):
            x = inputs[0]
            inputs = [x if isinstance(a, torch.Tensor) else
                      torch.tensor(a, dtype=torch.float32 if x.is_floating_point() or isinstance(a, float)
                                   else x.dtype, device=x.device) for a in two]
    # code that applies a bitwise operation reads integers: a floating operand it gets here (a tensor the harness holds
    # in floating point because it is stored in an NX8 format, a SuperGlue index) is its whole numbers, as int64
    if any(n.startswith("bitwise_") for n in getattr(getattr(forward, "__code__", None), "co_names", ())):
        inputs = [x.round().long() if isinstance(x, torch.Tensor) and x.is_floating_point() else x for x in inputs]
    if op == "upsample" and "size" not in consts:
        size = _upsample_size(args)
        if size is not None:
            consts["size"] = size
    if op == "upsample" and "align_corners" not in consts:     # `module.align_corners`: the call's third argument
        consts["align_corners"] = isinstance(args, (list, tuple)) and len(args) > 2 and args[2] is True
    module = types.SimpleNamespace(**consts)
    if op == "upsample" and inputs and inputs[0].dim() == 4:
        return torch.stack([call(forward, module, x, *inputs[1:]) for x in inputs[0]])
    return call(forward, module, *inputs)


def _cand(forward, kind, module, inputs, args):
    """The replacement's code called as the model run calls it (§4.6)."""
    return call_candidate(forward, kind, list(inputs), {**vars(module), CALL: args})


def reference(module, *ins, _round=None, **params):
    aten = torch.ops.aten
    r_ = _round or (lambda t, where: t)
    op0 = _cand(forward, 'select_where', module, [_v(ins[0], [1, 512, 512], [262144, 512, 1], 0), (_v(ins[1], [1, 512, 512], [262144, 512, 1], 0)).bool()], [_v(ins[0], [1, 512, 512], [262144, 512, 1], 0), (_v(ins[1], [1, 512, 512], [262144, 512, 1], 0)).bool(), -3.4028234663852886e+38])  # the replacement (step 0)
    r0 = aten.cat.default([_v(op0, [1, 512, 512], [262144, 512, 1], 0), module.bin_score], -1)
    op1 = _pick(r0, 0)  # step 0
    r0 = aten.cat.default([_v(op1, [1, 512, 513], [262656, 513, 1], 0), module.op2_const0], 1)
    op2 = _pick(r0, 0)  # step 0
    op2 = r_(op2, "s0")  # stored
    r0 = aten.add.Tensor(_v(op2, [1, 513, 513], [263169, 513, 1], 0), _v(ins[2], [1, 1, 513], [513, 513, 1], 0))
    op3 = _pick(r0, 0)  # step 1
    op3 = r_(op3, "s1")  # stored
    r0 = aten.logsumexp.default(_v(op3, [1, 513, 513], [263169, 513, 1], 0), [2])
    op4 = _pick(r0, 0)  # step 2
    return {"out0": _out(op4, [1, 513])}
# ---- end of the frozen reference ----


def fold(module, **params):
    """Pack the appended border and the bounded logarithm ramps by output tile."""
    rows = params['in0_d1']
    width = params['in0_d2']
    chunks = (params['out0_d1'] + 127) // 128
    segments = 64  # Four per octave through the supported width of 65536.
    coeff = torch.zeros(chunks + width + 1 + 3 * segments, 128, dtype=module.op2_const0.dtype)
    coeff[:chunks].view(-1)[:rows] = module.bin_score.flatten()
    border = module.op2_const0.flatten()
    coeff[rows // 128, rows % 128] = border[-1]
    coeff[chunks:chunks + width, rows % 128] = border[:-1]
    start = chunks + width
    coeff[start] = 1
    # Sum bounded ramps, avoiding cancellation between large spline terms.
    # Dyadic knots and widths are exact in e1, so the ramps meet without gaps.
    for i in range(segments):
        octave, part = divmod(i, 4)
        a, b = (4 + part) * 2.0 ** (octave - 2), (5 + part) * 2.0 ** (octave - 2)
        coeff[start + 1 + 3*i] = -a
        coeff[start + 2 + 3*i] = -(b - a)
        coeff[start + 3 + 3*i] = math.log(b / a) / (b - a)
    return {'coeff': coeff}
