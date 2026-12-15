"""Short readable formula for a kernel call, derived from the call's chain ops and params,
falling back to its aten records, then to the chain op names. No per-kernel hand-written text."""
import json
import re

VAR = {"in0": "x", "in1": "y", "in2": "z", "in3": "w"}
SUB = "₀₁₂₃₄₅₆₇₈₉"


def _name(ref):
    ref = str(ref).split(":")[0]
    if ref in VAR:
        return VAR[ref]
    m = re.fullmatch(r"step(\d+)", ref)
    if m:
        return "t" + "".join(SUB[int(c)] for c in m.group(1))
    return ref


def _num(v):
    if isinstance(v, float) and v == int(v):
        v = int(v)
    return str(v)


def _fn(op, p, a):
    """Formula for one known chain op, or None."""
    a0 = a[0] if a else "x"
    a1 = a[1] if len(a) > 1 else None
    if op == "gemm":
        return f"{a0}·Wᵀ + b" if p.get("bias") else f"{a0}·Wᵀ"
    if op == "bmm":
        return f"{a0}·{a1 or 'y'}  (batched matmul)"
    if op == "conv2d":
        g = p.get("groups", 1)
        kind = "conv2d" if g == 1 else ("depthwise conv2d" if g == p.get("cin") else f"grouped conv2d ({g} groups)")
        k = f"{p['kh']}×{p['kw']}, stride {p['stride']}" if "kh" in p else ""
        return f"{kind}({a0}, W{', ' + k if k else ''})" + (" + b" if p.get("bias") else "")
    if op == "binary":
        o, bc = p.get("op"), p.get("broadcast", "none")
        sym = {"add": " + ", "sub": " − ", "mul": "·"}.get(o)
        if sym is None:
            return None
        rhs = a1 or {"scalar": "s", "row": "r", "col": "c"}.get(bc, "y")
        s = f"{a0}{sym}{rhs}"
        note = {"scalar": "s = scalar constant", "row": "r broadcast along rows", "col": "c broadcast along columns"}.get(bc)
        return f"{s}  ({note})" if (a1 is None and note) else s
    if op == "unary":
        f = p.get("fn")
        if f == "clamp":
            return f"clamp({a0}, {_num(p.get('lo', 'lo'))}, {_num(p.get('hi', 'hi'))})"
        return {"neg": f"−{a0}", "relu": f"max({a0}, 0)", "relu6": f"min(max({a0}, 0), 6)",
                "gelu": f"{a0}·Φ({a0})  (GELU)", "exp": f"exp({a0})", "log": f"ln({a0})",
                "sqrt": f"√{a0}", "reciprocal": f"1/{a0}"}.get(f)
    if op == "row_norm":
        k = p.get("kind")
        if k == "layernorm":
            return f"({a0}−μ)/√(σ²+ε)·γ+β  (over last dim)"
        if k == "rmsnorm":
            return f"{a0}/√(mean({a0}²)+ε)·γ  (over last dim)"
    if op == "row_softmax":
        return f"softmax({a0}) over last dim"
    if op == "reduce_rows":
        k = p.get("kind")
        return {"mean": "mean", "sum": "sum", "max": "max"}[k] + f"({a0}) over last dim" if k in ("mean", "sum", "max") else None
    if op == "pool2d":
        return f"{p.get('kind')}-pool2d({a0}, {p.get('k')}×{p.get('k')}, stride {p.get('stride')})"
    if op == "relayout":
        return "relayout: same values, new layout"
    return None


def _name_heur(op, p, a):
    """Operation names the agents chose for special kernels: map by meaning."""
    a0 = a[0] if a else "x"
    if "lse" in op or "logsumexp" in op:
        ax = "axis 1" if ("axis1" in op or "column" in op) else "last dim"
        return f"ln Σ exp({a0}) over {ax}  (logsumexp)"
    if re.search(r"rms", op):
        return f"{a0}/√(mean({a0}²)+ε)·γ  (RMS norm)"
    if op in ("square_f32_tile", "magnitude_square", "self_product", "square_identity_view", "square_input_identity",
              "square_vector_terra", "integer_significand_square_lane"):
        return f"{a0}²"
    if op in ("interp_h_align", "sep_h"):
        return f"bilinear resize of {a0} along H"
    if op in ("interp_w_align", "sep_w"):
        return f"bilinear resize of {a0} along W"
    m = re.fullmatch(r"(pack|layout)_([hw])", op)
    if m:
        d = m.group(2)
        span = f" ({d}: {p.get(d + 'in', p.get('win' if d == 'w' else 'hin'))}→{p.get(d + 'out')})" if p.get(d + "out") else ""
        return f"relayout: same values, new layout{span}"
    if op == "phase_rearrange":
        return "relayout: same values, new layout (2×2 phase split)"
    if op == "phase_project":
        return f"{a0}·Wᵀ per 2×2 phase patch  ({p.get('in_channels')}→{p.get('out_channels')} channels)"
    if op == "conv1x1_phase":
        return f"{a0}·Wᵀ per pixel (1×1 conv, phase-split input)  ({p.get('a_in')}→{p.get('a_out')} channels)"
    if op in ("four_tap_align", "slab_bilinear"):
        return f"bilinear resize of {a0}"
    return None


def _aten(rec, a0):
    op = rec["op"].split("::", 1)[-1].split(".")[0]
    args = rec.get("args", [])
    sc = [v for v in args[1:] if isinstance(v, (int, float)) and not isinstance(v, bool)]
    c = _num(sc[0]) if sc else "c"
    table = {
        "tanh": f"tanh({a0})", "sigmoid": f"σ({a0})", "silu": f"{a0}·σ({a0})  (SiLU)", "silu_": f"{a0}·σ({a0})  (SiLU)",
        "hardswish_": f"{a0}·min(max({a0}+3, 0), 6)/6  (hardswish)", "hardswish": f"{a0}·min(max({a0}+3, 0), 6)/6  (hardswish)",
        "hardsigmoid": f"min(max({a0}+3, 0), 6)/6", "relu": f"max({a0}, 0)", "relu_": f"max({a0}, 0)",
        "gelu": f"{a0}·Φ({a0})  (GELU)", "square": f"{a0}²", "pow": f"{a0}^{c}", "neg": f"−{a0}",
        "rsqrt": f"1/√{a0}", "sqrt": f"√{a0}", "exp": f"exp({a0})", "log": f"ln({a0})",
        "ge": f"{a0} ≥ {c}", "gt": f"{a0} > {c}", "eq": f"[{a0} = y]", "where": "where(cond, x, y)",
        "clamp_min": f"max({a0}, {c})", "clamp": f"clamp({a0}, lo, hi)",
        "add": f"{a0} + y", "add_": f"{a0} + y", "sub": f"{a0} − y", "mul": f"{a0}·y", "div": f"{a0}/y", "div_": f"{a0}/y",
        "mean": f"mean({a0})", "sum": f"sum({a0})", "max": f"max({a0})", "argmax": f"argmax({a0})",
        "softmax": f"softmax({a0})", "logsumexp": f"ln Σ exp({a0})", "layer_norm": f"layernorm({a0})",
        "batch_norm": f"batchnorm({a0})", "rms_norm": f"rmsnorm({a0})", "linear": f"{a0}·Wᵀ + b", "addmm": f"{a0}·W + b",
        "matmul": f"{a0}·y", "conv2d": f"conv2d({a0}, W)", "conv1d": f"conv1d({a0}, W)",
        "max_pool2d": f"max-pool2d({a0})", "adaptive_avg_pool2d": f"adaptive-avg-pool2d({a0})",
        "upsample_bilinear2d": f"bilinear resize({a0})", "linalg_vector_norm": f"‖{a0}‖",
        "clone": "relayout: same values, new layout", "view": "relayout: same values, new layout",
        "reshape": "relayout: same values, new layout", "pad": f"pad({a0}, c)", "cat": "concatenate",
        "stack": "stack", "to": "cast to another format", "index": f"{a0}[idx]", "grid_sampler": "grid sample",
        "bitwise_not": f"NOT {a0}", "__or__": f"{a0} OR y", "topk": f"top-k({a0})", "floor_divide": f"⌊{a0}/c⌋", "remainder": f"{a0} mod c",
    }
    return table.get(op)


def step_formula(step, aten_recs, names):
    """-> (formula, source) for one chain step; source is 'chain', 'aten' or 'fallback'."""
    op, p = step["op"], step.get("params", {})
    f = _fn(op, p, names)
    if f:
        return f, "chain"
    f = _name_heur(op, p, names)
    if f:
        return f, "chain"
    if aten_recs:
        parts = [_aten(r, names[0] if names else "x") for r in aten_recs]
        if all(parts):
            return "; ".join(dict.fromkeys(parts)), "aten"
    return None, "fallback"


def call_formula(call_text):
    """-> (formula, source). Multi-step chains: `t₀ = …; t₁ = …; out = …`."""
    try:
        d = json.loads(call_text)
        chain = d["chain"]
    except Exception:
        return "unknown", "fallback"
    atens = {o.get("step"): o.get("aten", {}).get("records", []) for o in d.get("ops", [])}
    parts, srcs = [], []
    for i, st in enumerate(chain):
        names = [_name(r) for r in st.get("in", [])]
        f, src = step_formula(st, atens.get(i, []), names)
        if f is None:
            f = None
        parts.append(f)
        srcs.append(src)
    if "fallback" in srcs:
        label = " → ".join(s["op"] + (":" + str(s["params"].get(k)) if (k := next((k for k in ("op", "fn", "kind") if k in s.get("params", {})), None)) else "")
                           for s in chain)
        return "ops: " + label, "fallback"
    src = "aten" if "aten" in srcs else "chain"
    if len(parts) == 1:
        return (parts[0] if parts[0].startswith("relayout") else f"out = {parts[0]}"), src
    out = []
    for i, f in enumerate(parts):
        lhs = "out" if i == len(parts) - 1 else _name(f"step{i}")
        out.append(f"{lhs} = {f}")
    return "; ".join(out), src
