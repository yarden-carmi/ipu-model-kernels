{% set chunks = (s1_n + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set qe = cr.scalar ~ '.H' %}
{% set one = cr.scalar ~ '.L' %}
{% set slots = ['LR0', 'LR4', 'LR7', 'LR8'] %}
{% macro ds(last) %}{{ cr.width }}.{{ 'H' if last else 'L' }}{% endmacro %}
{% macro table(base) %}
    SUB LR5 LR0 CR1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR5 ; INC LR5 1 ;;
{% endfor %}
{% endmacro %}
{# Reduce each resident chunk while loading the next into a different slot. #}
{% macro reduce_row(base, op, fmt, act, dest_fmt) %}
    LD.MULT.CYCLIC LR1 {{ base }} LR0{% if chunks > 1 %} ; SET LR2 LR1{% endif %} ;;
{% for j in range(chunks) %}
    MULT.RC.VE {{ slots[j] }} CR1 0 LR0 {{ ds(loop.last) }} {{ fmt }} ; AGG.{{ op }}{% if loop.first %}.FIRST{% endif %} LR0 {{ ds(loop.last) }}{% if loop.last %} ; ACTIVATE.QUANTIZE {{ act }} {{ one }} {{ dest_fmt }} {{ cr.scalarbuf }} LR0{% else %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ base }} {{ slots[j+1] }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; INC LR4 128 ;;
    ADD LR7 LR4 LR4 ;;
    ADD LR8 LR7 LR4 ;;
{{ table(cr.lut_exp2) }}
exponentiate:
{{ reduce_row(cr.in0, 'MAX', q, 'identity', q) }}
    LD.MULT R1 LR0 {{ cr.scalarbuf }} ;;
{% for j in range(chunks) %}
    MULT.RC.VE {{ slots[j] }} {{ cr.log2e }} 0 LR0 {{ ds(loop.last) }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.EE LR4 {{ cr.log2e }} 0 LR0 {{ ds(loop.last) }} {{ q }} ; ACC.SUB ; LD.MULT R0 LR1 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds(loop.last) }} {{ cr.qf_bias }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE exp2 {{ ds(loop.last) }} {{ qe }} {{ cr.expbuf }} LR1 ;;
    INC LR1 1 {% if loop.last %}; BLT.S LR1 {{ cr.last_row }} exponentiate{% endif %} ;;
{% endfor %}

{{ table(cr.lut_reciprocal) }}
    SET LR1 CR0 ;;
normalize:
{{ reduce_row(cr.expbuf, 'SUM', qe, 'reciprocal', qe) }}
    LD.MULT R1 LR0 {{ cr.scalarbuf }} ;;
{% for j in range(chunks) %}
    MULT.RC.VE {{ slots[j] }} LR4 0 LR0 {{ ds(loop.last) }} {{ qe }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds(loop.last) }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 {% if loop.last %}; BLT.S LR1 {{ cr.last_row }} normalize{% endif %} ;;
{% endfor %}
    HALT ;;
