{% set full = cr.input_ds ~ '.L' %}
{% set tail = cr.input_ds ~ '.H' %}
{% set one = cr.output_ds ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set work = cr.qf_work ~ '.L' %}
{% macro ve(c, q) %}MULT.VE LR0 {{ c }} 0 LR0 {{ full }} {{ q }}{% endmacro %}
{% macro ee(idx, c, q) %}MULT.EE {{ idx }} {{ c }} 0 LR0 {{ full }} {{ q }}{% endmacro %}
{% macro spill(act, q, offset, ds=one) %}ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ q }} {{ cr.work }} {{ offset }}{% endmacro %}
{% macro load(reg, offset) %}LD.MULT {{ reg }} {{ offset }} {{ cr.work }}{% endmacro %}
{% macro agg(op, ds, q) %}{{ ve('CR1', q) }} ; AGG.{{ op }} LR0 {{ ds }}{% endmacro %}
{% macro out(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR8 CR1 ; SET LR9 CR1 ;;
    INC LR9 1 ; SET LR10 CR0 ; SET LR7 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; INC LR10 128 ; INC LR7 131 ;;
    {{ ve('CR0', qi) }} ; ACC.ADD.FIRST ; {{ spill('exp2', work, 'LR7') }} ;;
    SET LR6 CR1 ; INC LR7 2 ;;
log_bound:
    BLE.S LR12 LR6 log_bound_done ;;
    ADD LR6 LR6 LR6 ; INC LR7 1 ; BEQ CR0 CR0 log_bound ;;
log_bound_done:
    SET LR12 LR7 ;;
tile:
    SET LR4 CR0 ;;
    INC LR4 3 ;;
row:
    # Max over all physical chunks, excluding the last chunk's padding.
    SET LR5 LR1 ; SET LR6 CR1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ; BEQ LR6 LR13 max_single ;;
    {{ agg('MAX.FIRST', full, qi) }} ;;
max_next:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ; INC LR6 1 ;;
    BEQ LR6 LR13 max_tail ;;
    {{ agg('MAX', full, qi) }} ; BEQ CR0 CR0 max_next ;;
max_single:
    {{ agg('MAX.FIRST', tail, qi) }} ; BEQ CR0 CR0 max_done ;;
max_tail:
    {{ agg('MAX', tail, qi) }} ;;
max_done:
    {{ spill('identity', qi, 'LR0') }} ; SET LR7 CR0 ;;
    {{ load('R1', 'LR0') }} ; INC LR7 132 ;;
exp_next:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ ee('LR10', cr.log2e, qi) }} ; ACC.ADD.FIRST ; INC LR5 1 ;;
    {{ ve(cr.log2e, qi) }} ; ACC.SUB ; {{ spill('relu', work, 'LR8', full) }} ;;
    {{ load('R0', 'LR8') }} ;;
    {{ ve('CR1', work) }} ; ACC.SUB.FIRST ; {{ spill('exp2', work, 'LR7', full) }} ;;
    INC LR7 1 ; BLT.S LR5 LR1 exp_next ;;

    # Sum exponentials into one scalar; the padded exponentials never contribute.
    SET LR5 CR0 ;;
    INC LR5 132 ;;
    {{ load('R0', 'LR5') }} ;;
    INC LR5 1 ;;
    BEQ LR5 LR7 sum_single ;;
    {{ agg('SUM.FIRST', full, work) }} ;;
sum_next:
    {{ load('R0', 'LR5') }} ;;
    INC LR5 1 ;;
    BEQ LR5 LR7 sum_tail ;;
    {{ agg('SUM', full, work) }} ; BEQ CR0 CR0 sum_next ;;
sum_single:
    {{ agg('SUM.FIRST', tail, work) }} ; BEQ CR0 CR0 sum_done ;;
sum_tail:
    {{ agg('SUM', tail, work) }} ;;
sum_done:
    {{ spill('identity', work, 'LR9') }} ; SET LR7 CR0 ;;
    INC LR7 132 ; SET LR5 CR0 ;;
    INC LR5 131 ;;
    {{ load('R1', 'LR5') }} ;;

    # Inherited log approximation: sum quadratic segments over powers of two.
    # Each segment uses t = clamp(s / 2^k - 1, 0, 1).
log_next:
    {{ load('R0', 'LR9') }} ;;
    {{ ee('LR10', cr.two, work) }} ; ACC.ADD.FIRST ;;
    {{ ee('LR0', 'CR1', work) }} ; ACC.SUB ; {{ spill('relu', work, 'LR8') }} ;;
    {{ load('R0', 'LR8') }} ;;
    {{ ee('LR10', 'CR1', work) }} ; ACC.ADD.FIRST ;;
    {{ ee('LR0', 'CR1', work) }} ; ACC.SUB ; {{ spill('relu', work, 'LR8') }} ;;
    {{ load('R0', 'LR8') }} ;;
    {{ ee('LR10', cr.log_a, work) }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.work }} LR0 ;;
    {{ ee('LR0', cr.log_b, work) }} ; ACC.SUB ; {{ spill('identity', work, 'LR8') }} ;;
    {{ load('R0', 'LR8') }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ work }} ; ACC.ADD.FIRST ; {{ spill('identity', work, 'LR7') }} ;;
    INC LR7 1 ;;
    BEQ LR7 LR12 log_done ;;
    {{ load('R0', 'LR9') }} ;;
    {{ ee('LR0', cr.half, work) }} ; ACC.ADD.FIRST ; {{ spill('identity', work, 'LR9') }} ; BEQ CR0 CR0 log_next ;;
log_done:
    {{ load('R0', 'LR0') }} ; SET LR5 CR0 ;;
    {{ ve('CR1', qi) }} ; ACC.ADD.FIRST ; INC LR5 132 ;;
finish:
    {{ load('R0', 'LR5') }} ;;
    {{ ve('CR1', work) }} ; ACC.ADD ; INC LR5 1 ;;
    BLT.S LR5 LR7 finish ;;
    {{ spill('identity', work, 'LR4') }} ;;
    INC LR4 1 ; INC LR3 1 ; INC LR11 1 ;;
    BEQ LR11 LR15 gather ;;
    SET LR5 LR4 ;;
    DEC LR5 3 ;;
    BNE LR5 LR10 row ;;
gather:
    SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR5 3 ;;
gather_next:
    {{ load('R0', 'LR5') }} ;;
    {{ ve('CR1', work) }} ; AGG.SUM.FIRST LR6 {{ one }} ;;
    INC LR6 1 ; INC LR5 1 ;;
    BLT.S LR5 LR4 gather_next ;;
    BEQ LR11 LR15 batch_end ;;
    {{ out(full) }} ;;
    INC LR2 1 ; BEQ CR0 CR0 tile ;;
batch_end:
    {{ out(cr.output_ds ~ '.H') }} ;;
    INC LR2 1 ; SET LR11 CR0 ; BLT.S LR3 LR14 tile ;;
    HALT ;;
