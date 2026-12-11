{% set full = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set wide = cr.work_format ~ '.L' %}
{% set narrow = cr.work_format ~ '.H' %}
{% macro mult(c='CR1', q=qi, ra='LR0') %}MULT.VE {{ ra }} {{ c }} 0 LR0 {{ full }} {{ q }}{% endmacro %}
{% macro save(off, q, act='identity') %}ACTIVATE.QUANTIZE {{ act }} {{ full }} {{ q }} {{ cr.work }} {{ off }}{% endmacro %}
{% macro output(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
batch:
    SET LR11 CR0 ;;
tile:
    # The same max-first reduction as the outer layout, but one max per
    # lane: consecutive reduction samples are LR12 rows apart.
    SET LR3 LR1 ; SET LR4 LR13 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ mult() }} ; ACC.MAX.FIRST ; DEC LR4 1 ; ADD LR3 LR3 LR12 ;;
    BEQ LR4 CR0 max_done ;;
max_next:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ mult() }} ; ACC.MAX ; ADD LR3 LR3 LR12 ; DEC LR4 1 ;;
    BNE LR4 CR0 max_next ;;
max_done:
    # NX8 has no infinity or NaN encoding. Subtract before scaling,
    # and clamp against a positive exp2 argument from rounding.
    {{ save('LR0', qi) }} ;;
    SET LR3 LR1 ; SET LR4 LR13 ; SET LR5 CR1 ;;
    INC LR5 3 ; SET LR6 CR1 ; LD.MULT R1 LR0 {{ cr.work }} ;;
exp_next:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    {{ mult(ra='LR9') }} ; ACC.ADD.FIRST ; ADD LR3 LR3 LR12 ; DEC LR4 1 ;;
    {{ mult() }} ; ACC.SUB ; {{ save('LR6', wide, 'relu') }} ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mult(cr.neg_log2e, wide) }} ; ACC.ADD.FIRST ; {{ save('LR5', wide, 'exp2') }} ;;
    INC LR5 1 ; BNE LR4 CR0 exp_next ;;

    # Sum exponentials in FP32, with no rounding of partial sums.
    SET LR6 CR1 ;;
    INC LR6 3 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mult(q=wide) }} ; ACC.ADD.FIRST ; INC LR6 1 ;;
    BEQ LR6 LR5 sum_done ;;
sum_next:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mult(q=wide) }} ; ACC.ADD ; INC LR6 1 ;;
    BNE LR6 LR5 sum_next ;;
sum_done:
    SET LR7 CR1 ; SET LR8 CR1 ; SET LR4 CR1 ;;
    SET LR6 CR1 ;;
    INC LR7 1 ; INC LR8 4 ;;
    {{ save('LR7', narrow) }} ;;
    {{ mult('CR0', wide) }} ; ACC.ADD.FIRST ; {{ save('LR6', narrow, 'exp2') }} ;;
    LD.MULT R1 LR6 {{ cr.work }} ;;

    # ln(s) = sum_k ln(1 + clamp(s/2^k - 1, 0, 1)).
    # Approximate each term by the library's quadratic on [0, 1].
log_next:
    LD.MULT R0 LR7 {{ cr.work }} ;;
    {{ mult(q=narrow, ra='LR9') }} ; ACC.ADD.FIRST ;;
    {{ mult(q=narrow, ra='LR9') }} ; ACC.ADD ;;
    {{ mult(q=narrow) }} ; ACC.SUB ; {{ save('LR6', narrow, 'relu') }} ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mult(q=narrow, ra='LR9') }} ; ACC.ADD.FIRST ;;
    {{ mult(q=narrow) }} ; ACC.SUB ; {{ save('LR6', narrow, 'relu') }} ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR0 ;;
    {{ mult(cr.log_a, narrow, 'LR9') }} ; ACC.ADD.FIRST ;;
    {{ mult(cr.log_b, narrow) }} ; ACC.SUB ; {{ save('LR6', narrow) }} ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ narrow }} ; ACC.ADD.FIRST ; {{ save('LR8', narrow) }} ;;
    INC LR8 1 ; ADD LR4 LR4 LR4 ;;
    BGE.S LR4 LR13 log_done ;;
    LD.MULT R0 LR7 {{ cr.work }} ;;
    {{ mult(cr.half, narrow) }} ; ACC.ADD.FIRST ; {{ save('LR7', narrow) }} ; BEQ CR0 CR0 log_next ;;
log_done:
    LD.MULT R0 LR0 {{ cr.work }} ; SET LR6 CR1 ;;
    {{ mult() }} ; ACC.ADD.FIRST ; INC LR6 4 ;;
add_log:
    LD.MULT R0 LR6 {{ cr.work }} ;;
    {{ mult(q=narrow) }} ; ACC.ADD ; INC LR6 1 ;;
    BLT.S LR6 LR8 add_log ;;
    INC LR11 1 ; INC LR1 1 ;;
    BEQ LR11 LR12 final_store ;;
    {{ output(full) }} ;;
    INC LR2 1 ; BEQ CR0 CR0 tile ;;
final_store:
    {{ output(cr.ds_pair ~ '.H') }} ;;
    INC LR2 1 ; ADD LR1 LR1 LR14 ; INC LR10 1 ;;
    BLT.S LR10 LR15 batch ;;
    HALT ;;
