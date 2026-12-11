{% set full = cr.data ~ '.L' %}
{% set itail = cr.data ~ '.H' %}
{% set one = cr.stores ~ '.L' %}
{% set otail = cr.stores ~ '.H' %}
{% set wide = cr.work_qf ~ '.L' %}
{% set unit = cr.work_qf ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set work = cr.work %}

{% macro max_chunk(mode, ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.MAX{{ mode }} LR0 {{ ds }} ;;
{% endmacro %}

{% macro exp_chunk(ds, tail=false) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if tail %}
    # Clamp the distance before exp2: the physical padding is not part of m.
    MULT.EE LR10 {{ cr.log2e }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ;
        ACTIVATE.QUANTIZE relu {{ ds }} {{ wide }} {{ work }} LR9 ;;
    LD.MULT R0 LR9 {{ work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ wide }} ; ACC.SUB.FIRST ;
{% else %}
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.EE LR10 {{ cr.log2e }} 0 LR0 {{ full }} {{ qi }} ; ACC.SUB ;
{% endif %}
        ACTIVATE.QUANTIZE exp2 {{ ds }} {{ wide }} {{ work }} LR4 ;;
    INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR4 CR1 ; SET LR9 CR0 ;;
    INC LR9 19 ; SET LR2 CR1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ wide }} ; ACC.ADD.FIRST ;
        ACTIVATE.QUANTIZE exp2 {{ one }} {{ wide }} {{ work }} LR0 ;;
# Generate exact dyadic slopes in lanes 1..18 and finish with 2^-18 in lane 0.
slopes:
    LD.MULT R0 LR0 {{ work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ wide }} ; AGG.SUM.FIRST LR2 {{ one }} ;;
    MULT.EE LR0 {{ cr.half }} 0 LR0 {{ full }} {{ wide }} ; AGG.SUM.FIRST LR0 {{ one }} ;
        ACTIVATE.QUANTIZE identity {{ one }} {{ wide }} {{ work }} LR0 ; INC LR2 1 ;;
    BLT.S LR2 LR9 slopes ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ wide }} {{ work }} LR4 ;;
    LD.MULT.CYCLIC LR4 {{ work }} LR0 ;;
    SET LR1 CR0 ; SET LR6 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR15 CR0 ;;
    INC LR10 128 ; INC LR15 132 ;;
batch:
    SET LR7 CR0 ;;
tile:
    SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR11 4 ;;
row:
    SET LR3 LR1 ; SET LR2 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ;;
    BEQ LR12 CR0 max_single ;;
    {{ max_chunk('.FIRST', full) }}
    INC LR2 1 ;;
max_next:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ;;
    BEQ LR2 LR12 max_tail ;;
    {{ max_chunk('', full) }}
    INC LR2 1 ;;
    BEQ CR0 CR0 max_next ;;
max_single:
    {{ max_chunk('.FIRST', itail) }}
    BEQ CR0 CR0 max_done ;;
max_tail:
    {{ max_chunk('', itail) }}
max_done:
    ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ work }} LR0 ;;
    LD.MULT R1 LR0 {{ work }} ; SET LR1 LR3 ; SET LR2 CR0 ;;
    SET LR4 LR15 ; SET LR9 CR0 ;;
    INC LR9 2 ;;
    BEQ LR12 CR0 exp_tail ;;
exp_full:
    {{ exp_chunk(full) }}
    INC LR2 1 ; INC LR4 1 ;;
    BLT.S LR2 LR12 exp_full ;;
exp_tail:
    {{ exp_chunk(itail, true) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ wide }} ; ACC.ADD.FIRST ; SET LR4 LR15 ; SET LR2 CR0 ;;
    BEQ LR12 CR0 sum_tail ;;
sum_full:
    LD.MULT R0 LR4 {{ work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ wide }} ; AGG.SUM LR0 {{ full }} ; INC LR2 1 ; INC LR4 1 ;;
    BLT.S LR2 LR12 sum_full ;;
sum_tail:
    LD.MULT R0 LR4 {{ work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ wide }} ; AGG.SUM LR0 {{ itail }} ;
        ACTIVATE.QUANTIZE identity {{ one }} {{ wide }} {{ work }} LR9 ;;

    # For each power of two k, t = clamp(sum/k - 1, 0, 1).
    # Only one lane is fractional; sum t*(a-b*t) approximates ln(sum).
    LD.MULT R0 LR9 {{ work }} ; SET LR2 CR1 ;;
    LD.MULT R1 LR2 {{ work }} ; SET LR3 LR10 ;;
    INC LR3 1 ;;
    MULT.EE LR3 {{ cr.two }} 0 LR0 {{ full }} {{ wide }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ wide }} ; ACC.SUB ;
        ACTIVATE.QUANTIZE relu {{ full }} {{ unit }} {{ work }} LR9 ;;
    LD.MULT R0 LR9 {{ work }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ full }} {{ wide }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ unit }} ; ACC.SUB ;
        ACTIVATE.QUANTIZE relu {{ full }} {{ unit }} {{ work }} LR9 ;;
    LD.MULT R0 LR9 {{ work }} ;;
    MULT.EE LR3 {{ cr.log_a }} 0 LR0 {{ full }} {{ wide }} ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.log_b }} 0 LR0 {{ full }} {{ unit }} ; ACC.SUB ;
        ACTIVATE.QUANTIZE identity {{ full }} {{ unit }} {{ work }} LR9 ;;
    LD.MULT.CYCLIC LR9 {{ work }} LR10 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ unit }} ; AGG.SUM.FIRST LR0 {{ full }} ;
        LD.MULT R1 LR0 {{ work }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR0 {{ one }} ;
        ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ work }} LR11 ;;
    INC LR5 1 ; INC LR7 1 ; INC LR11 1 ;;
    BEQ LR7 LR13 pack ;;
    BLT.S LR5 LR10 row ;;
pack:
    SET LR11 CR0 ; SET LR2 CR0 ;;
    INC LR11 4 ;;
pack_lane:
    LD.MULT R0 LR11 {{ work }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR2 {{ one }} ; INC LR11 1 ;;
    INC LR2 1 ;;
    BLT.S LR2 LR5 pack_lane ;;
    BEQ LR7 LR13 end_batch ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ;;
    BEQ CR0 CR0 tile ;;
end_batch:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ otail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; INC LR8 1 ;;
    BLT.S LR8 LR14 batch ;;
    HALT ;;
