{% set full = cr.ds_input ~ '.L' %}
{% set tail = cr.ds_input ~ '.H' %}
{% set one = cr.ds_output ~ '.L' %}
{% set last = cr.ds_output ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set wide = cr.qf_work ~ '.L' %}
{% macro ve(c, q) %}MULT.VE LR0 {{ c }} 0 LR0 {{ full }} {{ q }}{% endmacro %}
{% macro ee(c) %}MULT.EE LR0 {{ c }} 0 LR0 {{ full }} {{ wide }}{% endmacro %}
{% macro lut(base) %}
    SET LR5 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR5 ;;
    INC LR5 1 ;;
{% endfor %}
{% endmacro %}
{% macro EXP(ds) %}
    LD.MULT R0 LR0 {{ cr.work }} ;;
    {{ ee(cr.log2e) }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ ve(cr.log2e, qi) }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ ds }} {{ wide }} {{ cr.work }} LR10 ; INC LR1 1 ;;
    LD.MULT R0 LR10 {{ cr.work }} ;;
    {{ ve('CR1', wide) }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ wide }} {{ cr.work }} LR7 ;;
    INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR9 CR1 ; SET LR10 CR1 ;;
    INC LR9 1 ; INC LR10 2 ; SET LR15 CR0 ;;
    {{ lut(cr.lut_exp2) }}
    SET LR5 CR0 ;;
    INC LR5 4 ;;
    {{ ve('CR0', qi) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ one }} {{ wide }} {{ cr.work }} LR5 ;;
    LD.MULT R1 LR5 {{ cr.work }} ;;
tile:
    SET LR3 CR0 ;;
row:
    # The inherited max-first reduction now aggregates across lanes and chunks.
    SET LR5 LR1 ; SET LR6 CR1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    BEQ LR6 LR12 max_single ;;
    {{ ve('CR1', qi) }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR5 1 ; INC LR6 1 ;;
max_next:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    BEQ LR6 LR12 max_tail ;;
    {{ ve('CR1', qi) }} ; AGG.MAX LR0 {{ full }} ; INC LR5 1 ; INC LR6 1 ; BEQ CR0 CR0 max_next ;;
max_tail:
    {{ ve('CR1', qi) }} ; AGG.MAX LR0 {{ tail }} ; BEQ CR0 CR0 max_done ;;
max_single:
    {{ ve('CR1', qi) }} ; AGG.MAX.FIRST LR0 {{ tail }} ;;
max_done:
    # NX8 inputs cannot encode infinity, so the reference's shift is the max.
    ACTIVATE.QUANTIZE identity {{ one }} {{ wide }} {{ cr.work }} LR0 ;;
    SET LR7 CR0 ; ADD LR5 LR1 LR12 ;;
    INC LR7 165 ; SUB LR5 LR5 CR1 ;;
    BEQ LR1 LR5 exp_tail ;;
exp_next:
    {{ EXP(full) }}
    BLT.S LR1 LR5 exp_next ;;
exp_tail:
    {{ EXP(tail) }}

    SET LR5 CR0 ; SET LR6 LR7 ;;
    INC LR5 165 ;;
    SUB LR6 LR6 CR1 ; LD.MULT R0 LR5 {{ cr.work }} ;;
    BEQ LR5 LR6 sum_single ;;
    {{ ve('CR1', wide) }} ; AGG.SUM.FIRST LR0 {{ full }} ; INC LR5 1 ;;
sum_next:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    BEQ LR5 LR6 sum_tail ;;
    {{ ve('CR1', wide) }} ; AGG.SUM LR0 {{ full }} ; INC LR5 1 ; BEQ CR0 CR0 sum_next ;;
sum_tail:
    {{ ve('CR1', wide) }} ; AGG.SUM LR0 {{ tail }} ; BEQ CR0 CR0 sum_done ;;
sum_single:
    {{ ve('CR1', wide) }} ; AGG.SUM.FIRST LR0 {{ tail }} ;;
sum_done:
    ACTIVATE.QUANTIZE identity {{ one }} {{ wide }} {{ cr.work }} LR9 ;;

    # ln(s) = sum_k ln(1 + clamp(s / 2^k - 1, 0, 1)).
    # Retain the segment quadratic t*(a-b*t), with coefficients for the
    # quantized exp2 and intermediate stores.
    SET LR6 CR1 ; SET LR7 CR1 ; SET LR5 {{ cr.lanes }} ;;
    INC LR7 4 ;;
log_next:
    LD.MULT R0 LR9 {{ cr.work }} ;;
    {{ ee('CR1') }} ; ACC.SUB.FIRST ;;
    {% for i in range(2) %}
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ wide }} ; ACC.ADD {% if i == 1 %}; ACTIVATE.QUANTIZE relu {{ one }} {{ wide }} {{ cr.work }} LR10 {% endif %};;
    {% endfor %}
    LD.MULT R0 LR10 {{ cr.work }} ;;
    {{ ee('CR1') }} ; ACC.SUB.FIRST ;;
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ wide }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ one }} {{ wide }} {{ cr.work }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.work }} ;;
    {{ ee(cr.log_a) }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.work }} LR0 ;;
    {{ ee(cr.log_b) }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ one }} {{ wide }} {{ cr.work }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ wide }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ one }} {{ wide }} {{ cr.work }} LR7 ;;
    ADD LR6 LR6 LR6 ; INC LR7 1 ;;
    BLE.S LR8 LR6 log_done ;;
    LD.MULT R0 LR9 {{ cr.work }} ;;
    {{ ee(cr.half) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ one }} {{ wide }} {{ cr.work }} LR9 ; BEQ CR0 CR0 log_next ;;
log_done:
    LD.MULT R0 LR0 {{ cr.work }} ; SET LR5 CR1 ;;
    {{ ee('CR1') }} ; AGG.SUM.FIRST LR0 {{ one }} ; INC LR5 4 ;;
finish:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ ee('CR1') }} ; AGG.SUM LR0 {{ one }} ; INC LR5 1 ;;
    BLT.S LR5 LR7 finish ;;
    SET LR5 LR3 ;;
    INC LR5 37 ;;
    ACTIVATE.QUANTIZE identity {{ one }} {{ wide }} {{ cr.work }} LR5 ; INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR15 LR13 full_tile ;;
    BLT.S LR3 LR11 row ;;
    BEQ CR0 CR0 pack ;;
full_tile:
    BLT.S LR3 {{ cr.lanes }} row ;;
pack:
    SET LR6 LR3 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    INC LR5 37 ;;
pack_next:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    {{ ee('CR1') }} ; AGG.SUM.FIRST LR3 {{ one }} ; INC LR5 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 LR6 pack_next ;;
    BLT.S LR15 LR13 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ last }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR15 CR0 ; BEQ CR0 CR0 stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR15 1 ;;
stored:
    INC LR2 1 ;;
    BLT.S LR4 LR14 tile ;;
    HALT ;;
