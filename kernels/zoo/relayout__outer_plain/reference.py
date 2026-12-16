# ---- frozen reference (stage 1): do not change ----
"""A relayout call reference (spec 4.9 A relayout call): the input, unchanged, byte for byte."""
import torch


def reference(module, *ins, _round=None, **params):
    return {"out0": ins[0].reshape([1, 256, 120, 160]).clone()}
# ---- end of the frozen reference ----


def fold(module, **params):
    return {}
