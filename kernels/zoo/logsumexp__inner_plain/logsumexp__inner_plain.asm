{% set full = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set wide = cr.qf_work ~ '.L' %}
{% set unit = qi %}
{% macro ve(c, q) %}MULT.VE LR0 {{ c }} 0 LR0 {{ full }} {{ q }}{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR8 CR1 ; SET LR9 CR1 ;;
    SET LR10 CR1 ; INC LR9 1 ; SET LR11 CR1 ;;
    INC LR11 3 ; SET LR4 CR0 ; INC LR10 2 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR7 CR0 ;;
    INC LR7 36 ; {{ ve('CR0', qi) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ unit }} {{ cr.work }} LR7 ;;
    LD.MULT R1 LR7 {{ cr.work }} ;;
batch:
    SET LR3 CR0 ;;
tile:
    # Each lane owns a column. Step by the padded row pitch until the
    # entire reduction is complete, including for the final column tile.
    SET LR5 LR1 ; SET LR6 CR1 ;;
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    {{ ve('CR1', qi) }} ; ACC.MAX.FIRST ; ADD LR5 LR5 {{ cr.chunks }} ;;
    BEQ LR6 LR14 max_done ;;
max_next:
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR6 1 ;;
    {{ ve('CR1', qi) }} ; ACC.MAX ; ADD LR5 LR5 {{ cr.chunks }} ; BLT.S LR6 LR14 max_next ;;
max_done:
    # NX8 inputs cannot represent infinity, so the reference's shift is
    # always the finite maximum in the supported tensor formats.
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ; SET LR5 LR1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    INC LR7 37 ;;
exp_next:
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR6 1 ;;
    MULT.RC.VE LR0 {{ cr.log2e }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ADD LR5 LR5 {{ cr.chunks }} ;;
    {{ ve(cr.log2e, qi) }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ full }} {{ wide }} {{ cr.work }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.work }} ;;
    {{ ve('CR1', wide) }} ; ACC.SUB.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ wide }} {{ cr.work }} LR7 ;;
    INC LR7 1 ; BLT.S LR6 LR14 exp_next ;;

    SET LR5 CR0 ;;
    INC LR5 37 ;;
    LD.MULT R0 LR5 {{ cr.work }} ;;
    INC LR5 1 ;;
    {{ ve('CR1', wide) }} ; ACC.ADD.FIRST ; BEQ LR5 LR7 sum_done ;;
sum_next:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    INC LR5 1 ;;
    {{ ve('CR1', wide) }} ; ACC.ADD ; BLT.S LR5 LR7 sum_next ;;
sum_done:
    ACTIVATE.QUANTIZE identity {{ full }} {{ unit }} {{ cr.work }} LR9 ;;

    # ln(s) = sum_k ln(1 + clamp(s / 2^k - 1, 0, 1)).
    # Approximate each segment with t*(a-b*t); a-b approximates ln(2).
    SET LR6 CR1 ; SET LR12 CR1 ; SET LR7 CR0 ;;
    INC LR12 4 ; INC LR7 128 ;;
log_next:
    LD.MULT R0 LR9 {{ cr.work }} ;;
    MULT.EE LR7 {{ cr.two }} 0 LR0 {{ full }} {{ unit }} ; ACC.ADD.FIRST ;;
    {{ ve('CR1', unit) }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ full }} {{ unit }} {{ cr.work }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.work }} ;;
    MULT.EE LR7 CR1 0 LR0 {{ full }} {{ unit }} ; ACC.ADD.FIRST ;;
    {{ ve('CR1', unit) }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ full }} {{ unit }} {{ cr.work }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.work }} ;;
    MULT.EE LR7 {{ cr.log_a }} 0 LR0 {{ full }} {{ unit }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.work }} LR0 ;;
    {{ ve(cr.log_b, unit) }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ unit }} {{ cr.work }} LR11 ;;
    LD.MULT R0 LR11 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ unit }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ unit }} {{ cr.work }} LR12 ;;
    ADD LR6 LR6 LR6 ; INC LR12 1 ;;
    BLE.S LR14 LR6 log_done ;;
    LD.MULT R0 LR9 {{ cr.work }} ;;
    {{ ve(cr.half, unit) }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ unit }} {{ cr.work }} LR9 ;;
    BEQ CR0 CR0 log_next ;;
log_done:
    LD.MULT R0 LR0 {{ cr.work }} ; SET LR5 CR1 ;;
    {{ ve('CR1', qi) }} ; ACC.ADD.FIRST ; INC LR5 4 ;;
finish:
    LD.MULT R0 LR5 {{ cr.work }} ;;
    INC LR5 1 ;;
    {{ ve('CR1', unit) }} ; ACC.ADD ; BLT.S LR5 LR12 finish ;;
    INC LR3 1 ;;
    BEQ LR3 {{ cr.chunks }} final_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR1 1 ; BEQ CR0 CR0 tile ;;
final_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR4 1 ;;
    # Rebase from the last tile to the next batch's first tile.
    ADD LR1 LR1 LR13 ;;
    SUB LR1 LR1 LR3 ;;
    INC LR1 1 ; BLT.S LR4 LR15 batch ;;
    HALT ;;
