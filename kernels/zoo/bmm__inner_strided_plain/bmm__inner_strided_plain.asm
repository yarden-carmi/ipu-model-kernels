{% set k = cr.widths ~ '.L' %}
{% set n = cr.widths ~ '.H' %}
{% set one = cr.one_and_exp ~ '.L' %}
{% set qe = cr.one_and_exp ~ '.H' %}
{% set ql = cr.shift_width ~ '.H' %}
{% set wider = cr.shift_width ~ '.L' %}
{% macro count(reg, value) %}
{% if value > 255 %}
{{ count(reg, value // 2) }}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% if value % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% else %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ value }} ;;
{% endif %}
{% endmacro %}
{% macro lut(base) %}
    SET LR13 CR0 ;;
    DEC LR13 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR13 ; INC LR13 1 ;;
{% endfor %}
{% endmacro %}
{% macro dot() -%}
    MULT.RC.VV LR9 R0 0 LR0 {{ k }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ k }} ; INC LR8 1
{%- endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    SET LR1 CR0 ; SET LR14 CR1 ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR9 CR0 ; SET LR11 CR1 ;;
    DEC LR1 1 ;;
{{ count('LR4', s0_b) }}
    DEC LR4 1 ;;
head:
    SET LR10 CR0 ;;
{{ count('LR5', s0_m) }}
    DEC LR5 1 ;;
query:
    {# The heads view is contiguous in (head, query, k) order. Two
       consecutive queries share a physical row, including across heads. #}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR7 LR6 ; SET LR8 CR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ one }} {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ one }} ;;
{% if s0_n > 1 %}
column:
    {{ dot() }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ; BLT.S LR8 LR15 column ;;
{% endif %}
    {{ dot() }} ; LD.MULT R0 LR10 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ wider }} {{ ql }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ wider }} {{ ql }} {{ cr.tmp }} LR0 ; SET LR2 CR0 ;;
    INC LR2 14 ;;
center:
    {# Lane zero is reserved for the reduction. Keep the true logits in
       R_ACC and subtract a conservative fraction of the positive maximum.
       Quantize only the positive shadow used to estimate the next maximum. #}
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ n }} {{ ql }} ; AGG.MAX.FIRST LR0 {{ n }} ; ACTIVATE.QUANTIZE relu {{ one }} {{ ql }} {{ cr.tmp }} LR14 ;;
    LD.MULT R1 LR14 {{ cr.tmp }} ;;
    MULT.EE LR12 {{ cr.coarse_step }} 0 LR0 {{ wider }} {{ ql }} ; ACC.SUB ; ACTIVATE.QUANTIZE relu {{ wider }} {{ ql }} {{ cr.tmp }} LR0 ; DEC LR2 1 ; BNE LR2 CR0 center ;;
    ADD LR2 LR10 LR5 ;;
    LD.MULT R0 LR2 {{ cr.bias }} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ wider }} {{ ql }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ wider }} {{ ql }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ n }} {{ ql }} ; AGG.MAX.FIRST LR0 {{ n }} ; ACTIVATE.QUANTIZE relu {{ one }} {{ ql }} {{ cr.tmp }} LR14 ;;
    LD.MULT R1 LR14 {{ cr.tmp }} ;;
{{ lut(cr.lut_exp2) }}
    MULT.RC.VE LR11 {{ cr.log2e }} 0 LR0 {{ n }} {{ ql }} ; ACC.ADD.FIRST ;;
    MULT.EE LR12 {{ cr.log2e }} 0 LR0 {{ n }} {{ ql }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ n }} {{ qe }} {{ cr.tmp }} LR0 ;;

    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR12 ;;
{{ lut(cr.lut_reciprocal) }}
    MULT.RC.VE LR12 CR1 0 LR0 {{ n }} {{ qe }} ; AGG.SUM.FIRST LR0 {{ n }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ qe }} {{ cr.tmp }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.tmp }} ;;
    MULT.RC.VE LR12 LR0 0 LR0 {{ n }} {{ qe }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ n }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR10 1 ; BEQ LR9 CR0 lower_done ;;
    INC LR3 1 ; DEC LR9 64 ; B advance ;;
lower_done:
    INC LR9 64 ;;
advance:
    DEC LR5 1 ; BNE LR5 CR0 query ;;

    BEQ LR4 CR0 finish ;;
    ADD LR6 LR7 CR1 ; DEC LR4 1 ; B head ;;
finish:
    HALT ;;
