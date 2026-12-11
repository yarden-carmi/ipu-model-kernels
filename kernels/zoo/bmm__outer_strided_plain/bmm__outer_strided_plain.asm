{% set ds = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qw = cr.qf_bias ~ '.L' %}
{% set ql = cr.logitq ~ '.L' %}
{% set qe = cr.logitq ~ '.H' %}
{% macro lut(table) %}
    SUB LR11 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR11 ; INC LR11 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR12 CR0 ; DEC LR3 1 ;;
    INC LR12 128 ;;
head:
    SET LR5 LR9 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    ADD LR8 LR1 {{ cr.steps }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR12 ;;
row:
    SET LR2 LR1 ; SET LR6 LR8 ; SET LR7 CR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR7 {{ s0_k }} ;;
{% macro mac(first, slot='LR0') %}
    MULT.RC.VE {{ slot }} LR10 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% if s0_k > 1 %}
    {{ mac(true, 'LR12') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ; BEQ LR7 CR1 last ;;
reduce:
    {{ mac(false) }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; INC LR6 1 ; BNE LR7 CR1 reduce ;;
last:
{% endif %}
{# Preserve the stored BMM rounding before adding bias in dot-product units. #}
    {{ mac(s0_k == 1, 'LR12' if s0_k == 1 else 'LR0') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ ql }} {{ cr.tmp }} LR0 ; LD.MULT R1 LR14 {{ cr.bias }} ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ ql }} ; ACC.ADD.FIRST ;;
    MULT.VE LR12 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ ds }} {{ ql }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ ql }} ; AGG.MAX.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ ql }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    {{ lut(cr.lut_exp2) }}
    MULT.VE LR0 {{ cr.expscale }} 0 LR0 {{ ds }} {{ ql }} ; ACC.ADD.FIRST ;;
    MULT.EE LR12 {{ cr.expscale }} 0 LR0 {{ ds }} {{ ql }} ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds }} {{ qe }} {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    {{ lut(cr.lut_reciprocal) }}
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qe }} ; AGG.SUM.FIRST LR0 {{ ds }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ qe }} {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ ds }} {{ qe }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR14 1 ; INC LR10 1 ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    INC LR1 {{ s0_k }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    HALT ;;
