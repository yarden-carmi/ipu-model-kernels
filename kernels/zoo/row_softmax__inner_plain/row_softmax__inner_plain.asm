{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set row = cr.ds_row ~ '.L' %}
{% set one = cr.ds_row ~ '.H' %}
{% set work = cr.work ~ '.L' %}
{% macro lut(table) %}
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ;;
    INC LR8 128 ; DEC LR2 1 ;;
batch:
    ADD LR3 LR2 LR8 ; ADD LR4 LR2 CR1 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.rows }} exp_setup ;;
    SET LR3 {{ cr.rows }} ;;
exp_setup:
{{ lut(cr.lut_exp2) }}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{# Keep logits in R0 while rounding the single maximum back in the input format. #}
exponent:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ row }} {{ qi }} ; AGG.MAX.FIRST LR0 {{ row }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ qi }} {{ cr.tmp }} LR0 ; INC LR4 1 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ row }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.EE LR8 {{ cr.log2e }} 0 LR0 {{ row }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ row }} {{ work }} {{ cr.weights }} LR5 ; INC LR5 1 ; BLT.S LR4 LR3 exponent ;;

{# Reduce weights into adjacent accumulator lanes for one reciprocal store. #}
{{ lut(cr.lut_reciprocal) }}
    SET LR4 CR0 ; SET LR7 CR0 ; SUB LR9 LR5 CR1 ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR4 {{ cr.weights }} ;;
    BEQ LR4 LR5 sum_last ;;
sum_next:
    MULT.VE LR0 CR1 0 LR0 {{ row }} {{ work }} ; AGG.SUM.FIRST LR7 {{ row }} ; LD.MULT R0 LR4 {{ cr.weights }} ; INC LR7 1 ; INC LR4 1 ; BLT.S LR4 LR9 sum_next ;;
sum_last:
    MULT.VE LR0 CR1 0 LR0 {{ row }} {{ work }} ; AGG.SUM.FIRST LR7 {{ row }} ; INC LR7 1 ;;
    BEQ LR3 {{ cr.rows }} recip_tail ;;
    ACTIVATE.QUANTIZE reciprocal {{ cr.ds_batch }}.L {{ work }} {{ cr.tmp }} LR0 ; B normalize_setup ;;
recip_tail:
    ACTIVATE.QUANTIZE reciprocal {{ cr.ds_batch }}.H {{ work }} {{ cr.tmp }} LR0 ;;
normalize_setup:
    LD.MULT R1 LR0 {{ cr.tmp }} ; SET LR4 CR0 ; SET LR7 LR8 ;;
    LD.MULT.CYCLIC LR4 {{ cr.weights }} LR0 ;;
    DEC LR7 1 ; BEQ LR4 LR5 norm_last ;;
{% macro norm() %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ row }} {{ work }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ row }} {{ qo }} {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR7 1
{%- endmacro %}
normalize:
{{ norm() }} ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR0 ; INC LR4 1 ; BLT.S LR4 LR9 normalize ;;
norm_last:
{{ norm() }} ;;
    BLT.S LR3 {{ cr.rows }} batch ;;
    HALT ;;
