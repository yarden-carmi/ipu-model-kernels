{% set ds = cr.ds_pair ~ '.L' %}
{% set one = cr.ds_pair ~ '.H' %}
{% set logits = cr.scratch_formats ~ '.L' %}
{% set exp = cr.scratch_formats ~ '.H' %}
{% set split = cr.split_format ~ '.L' %}
{% set dot = cr.split_format ~ '.H' %}
{% macro lut(table) %}
    SUB LR5 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR5 ; INC LR5 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR15 CR0 ; SET LR4 CR0 ;;
    INC LR15 128 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SUB LR10 LR0 CR1 ;;
head:
    SET LR6 CR0 ;;
row:
    SET LR7 LR2 ; SUB LR8 LR0 CR1 ; SUB LR9 LR14 CR1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ; BEQ LR9 CR0 last_dot ;;
dots:
    MULT.RC.VV LR3 R0 0 LR0 {{ dot }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ dot }} ; INC LR8 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 dots ;;
last_dot:
    MULT.RC.VV LR3 R0 0 LR0 {{ dot }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ dot }} ; INC LR8 1 ; LD.MULT R1 LR6 {{ cr.bias }} ;;
    MULT.VE LR15 CR1 0 LR0 {{ ds }} {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ split }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ; SET LR5 CR1 ; SET LR1 CR1 ;;
    INC LR1 1 ; MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ split }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ split }} {{ cr.work }} LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ split }} ; AGG.MAX.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ split }} {{ cr.work }} LR5 ;;
    LD.MULT R1 LR5 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ split }} ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.work }} ;;
    MULT.EE LR15 CR1 0 LR0 {{ ds }} {{ split }} ; ACC.SUB ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ split }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logits }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logits }} ; AGG.MAX.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ logits }} {{ cr.work }} LR5 ;;
    LD.MULT R1 LR5 {{ cr.work }} ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 {{ cr.log2e }} 0 LR0 {{ ds }} {{ logits }} ; ACC.ADD.FIRST ;;
    MULT.EE LR15 {{ cr.log2e }} 0 LR0 {{ ds }} {{ logits }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ exp }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
{{ lut(cr.lut_reciprocal) }}
    MULT.RC.VS LR0 0 LR0 {{ ds }} {{ exp }} ; AGG.SUM.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ exp }} {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ ds }} {{ exp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ exp }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ exp }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
{% if s0_k == 64 %}
    BNE LR3 CR0 next_a_row ;;
    INC LR3 64 ; B next_query ;;
next_a_row:
    SET LR3 CR0 ; INC LR4 1 ;;
next_query:
{% else %}
    INC LR4 1 ;;
{% endif %}
    INC LR6 1 ;;
    BLT.S LR6 LR13 row ;;
    ADD LR2 LR2 LR14 ; DEC LR12 1 ; BEQ LR12 CR1 done ;;
    B head ;;
done:
    HALT ;;
