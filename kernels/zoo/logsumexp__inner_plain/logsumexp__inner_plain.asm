{% set full = cr.ds_pair ~ '.L' %}
{% set tail = cr.ds_pair ~ '.H' %}
{% set one = cr.ds_output ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set wide = cr.work_format ~ '.L' %}
{% set scalar = cr.work_format ~ '.H' %}
{% macro ve(c, q=qi) %}MULT.VE LR0 {{ c }} 0 LR0 {{ full }} {{ q }}{% endmacro %}
{% macro ee(idx, c, q=qi) %}MULT.EE {{ idx }} {{ c }} 0 LR0 {{ full }} {{ q }}{% endmacro %}
{% macro save(ds, q, off, act='identity') %}ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ q }} {{ cr.work }} {{ off }}{% endmacro %}
{% macro sum_exp(first, ds) %}
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ ve('CR1', wide) }} ; AGG.SUM{{ '.FIRST' if first else '' }} LR0 {{ ds }} ; INC LR5 1 ;;
{% endmacro %}
{% macro exp_chunk(ds) %}
    {{ ve('CR1') }} ; ACC.SUB ; {{ save(ds, wide, 'LR4', 'relu') }} ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    {{ ve(cr.log2e, wide) }} ; ACC.SUB.FIRST ; {{ save(ds, wide, 'LR7', 'exp2') }} ;;
    INC LR7 1 ;;
{% endmacro %}
{% macro init(reg, n) %}
    SET {{ reg }} CR0 ;;
{% for bit in range(31, -1, -1) if 2 ** bit <= n %}
{% if not loop.first %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endif %}
{% if n // (2 ** bit) % 2 %}
    INC {{ reg }} 1 ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR10 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; INC LR3 128 ;;
batch:
    SET LR11 CR0 ;;
tile:
    SET LR9 CR0 ; SET LR8 CR0 ;;
    INC LR8 36 ;;
row:
    # Max-first reduction, now across all chunks of one logical row.
    SET LR6 LR1 ; SET LR4 {{ cr.chunks_cr }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR4 1 ;;
    INC LR1 1 ;;
    BEQ LR4 CR0 max_single ;;
    {{ ve('CR1') }} ; AGG.MAX.FIRST LR0 {{ full }} ;;
max_next:
    LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR4 1 ;;
    INC LR1 1 ;;
    BEQ LR4 CR0 max_tail ;;
    {{ ve('CR1') }} ; AGG.MAX LR0 {{ full }} ; BEQ CR0 CR0 max_next ;;
max_tail:
    {{ ve('CR1') }} ; AGG.MAX LR0 {{ tail }} ; BEQ CR0 CR0 max_done ;;
max_single:
    {{ ve('CR1') }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
max_done:
    # NX8 inputs have no infinity encoding. Preserve the finite row maximum
    # without rescaling it before subtraction (large equal values must cancel).
    {{ save(one, qi, 'LR0') }} ;;
    LD.MULT R1 LR0 {{ cr.work }} ; SET LR5 LR3 ; SET LR7 LR3 ;;
    INC LR5 36 ; INC LR7 36 ;;
exp_next:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ ee('LR3', 'CR1') }} ; ACC.ADD.FIRST ; INC LR6 1 ;;
    SET LR4 CR1 ;;
    BEQ LR6 LR1 exp_tail ;;
    {{ exp_chunk(full) }}
    BEQ CR0 CR0 exp_next ;;
exp_tail:
    # Exclude padding from both scratch quantizers, not just from the sum.
    {{ exp_chunk(tail) }}

    ADD LR4 LR5 CR1 ;;
    BEQ LR4 LR7 sum_single ;;
    {{ sum_exp(true, full) }}
sum_next:
    ADD LR4 LR5 CR1 ;;
    BEQ LR4 LR7 sum_tail ;;
    {{ sum_exp(false, full) }}
    BEQ CR0 CR0 sum_next ;;
sum_tail:
    {{ sum_exp(false, tail) }}
    BEQ CR0 CR0 sum_done ;;
sum_single:
    {{ sum_exp(true, tail) }}
sum_done:
    SET LR4 CR1 ; SET LR5 CR1 ; SET LR6 CR1 ;;
    SET LR7 CR1 ;;
    INC LR5 1 ; INC LR7 3 ;;
    {{ save(one, scalar, 'LR5') }} ;;
    {{ ve('CR0', wide) }} ; ACC.ADD.FIRST ; {{ save(one, qi, 'LR4', 'exp2') }} ;;
    LD.MULT R1 LR4 {{ cr.work }} ;;

    # ln(s) = sum_k ln(1 + clamp(s/2^k - 1, 0, 1)).
    # Retain the starting kernel's piecewise quadratic approximation.
log_next:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ ee('LR3', 'CR1') }} ; ACC.ADD.FIRST ;;
    {{ ee('LR3', 'CR1') }} ; ACC.ADD ;;
    {{ ve('CR1', scalar) }} ; ACC.SUB ; {{ save(one, scalar, 'LR4', 'relu') }} ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    {{ ee('LR3', 'CR1') }} ; ACC.ADD.FIRST ;;
    {{ ve('CR1', scalar) }} ; ACC.SUB ; {{ save(one, scalar, 'LR4', 'relu') }} ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.work }} LR0 ;;
    {{ ee('LR3', cr.log_a) }} ; ACC.ADD.FIRST ;;
    {{ ve(cr.log_b, scalar) }} ; ACC.SUB ; {{ save(one, scalar, 'LR4') }} ;;
    LD.MULT R0 LR4 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ scalar }} ; ACC.ADD.FIRST ; {{ save(one, scalar, 'LR7') }} ;;
    ADD LR6 LR6 LR6 ; INC LR7 1 ;;
    BGE.S LR6 LR12 log_done ;;
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ ve(cr.half, scalar) }} ; ACC.ADD.FIRST ; {{ save(one, scalar, 'LR5') }} ; BEQ CR0 CR0 log_next ;;
log_done:
    LD.MULT R0 LR0 {{ cr.work }} ; SET LR5 CR1 ;;
    {{ ve('CR1') }} ; ACC.ADD.FIRST ; INC LR5 3 ;;
finish_row:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    INC LR5 1 ;;
    {{ ve('CR1', scalar) }} ; ACC.ADD ; BLT.S LR5 LR7 finish_row ;;
    {{ save(one, qo, 'LR8') }} ;;
    INC LR8 1 ; INC LR9 1 ;;
    ADD LR6 LR11 CR1 ;;
    BEQ LR6 LR14 row_tail ;;
    BLT.S LR9 LR3 row ;;
    BEQ CR0 CR0 pack_setup ;;
row_tail:
    BLT.S LR9 LR13 row ;;
pack_setup:
    SET LR8 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR8 36 ;;
pack:
    LD.MULT R0 LR8 {{ cr.work }} ; DEC LR9 1 ;;
    {{ ve('CR1', qo) }} ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR8 1 ;;
    ADDBI LRD6 1 ; BNE LR9 CR0 pack ;;
    INC LR11 1 ;;
    BEQ LR11 LR14 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; BEQ CR0 CR0 tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_output }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR10 1 ;;
    BLT.S LR10 LR15 batch ;;
    HALT ;;
