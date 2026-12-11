{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro vec(acc) %}MULT.VE LR8 CR1 0 LR8 {{ full }} {{ q }} ; {{ acc }}{% endmacro %}
{# Gather a contiguous segment of the pooled spatial plane into one row. #}
{% macro gather(n, tag) %}
    SET LR7 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR5 {{ cr.pooled }} ;;
    DEC LR7 1 ; INC LR9 {{ n - 2 }} ;;
gather_{{ tag }}:
    MULT.EE LR4 CR1 0 LR8 {{ full }} {{ q }} ; AGG.SUM.FIRST LR7 {{ cr.gather_ds }}.L ; INC LR7 1 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.pooled }}{% if n > 1 %} ; BLT.S LR7 LR9 gather_{{ tag }}{% endif %} ;;
    ACTIVATE.QUANTIZE {{ act }} {{ full if n == 128 else (cr.tails ~ ('.L' if tag.startswith('full') else '.H')) }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro group(rows, tag) %}
    {% set n = rows * out0_d3 %}
    {% for x in range(0, n, 128) %}
    {% set count = [128, n-x] | min %}
    {{ gather(count, tag ~ '_' ~ x) }}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR3 CR0 ; DEC LR1 1 ;;
batch:
    SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
row:
    SET LR5 LR0 ; SET LR9 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
pool:
    {{ vec('ACC.MAX.FIRST') }} ; ADD LR6 LR5 CR1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ vec('ACC.MAX') }} ; ADD LR6 LR5 {{ cr.row_step }} ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ vec('ACC.MAX') }} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    {{ vec('ACC.MAX') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.pooled }} LR7 ; INC LR7 1 ; INC LR5 {{ stride }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR9 1 ; BLT.S LR9 LR11 pool ;;
    ADD LR0 LR0 {{ cr.y_step }} ; INC LR2 1 ; BLT.S LR2 LR12 row ;;
    SET LR4 CR0 ;;
channel:
    SET LR5 CR0 ; SET LR10 CR0 ;;
    {% if out0_d2 // 9 %}
groups:
    {{ group(9, 'full') }}
    INC LR10 1 ; BLT.S LR10 LR13 groups ;;
    {% endif %}
    {% if out0_d2 % 9 %}
    {{ group(out0_d2 % 9, 'tail') }}
    {% if (9 * out0_d3 + 127) // 128 > ((out0_d2 % 9) * out0_d3 + 127) // 128 %}
    {% for z in range((9 * out0_d3 + 127) // 128 - ((out0_d2 % 9) * out0_d3 + 127) // 128) %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.zero }}.L {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {% endif %}
    {% endif %}
    INC LR4 1 ; BLT.S LR4 LR14 channel ;;
    ADD LR0 LR0 {{ cr.input_fix }} ; INC LR3 1 ; BLT.S LR3 LR15 batch ;;
    HALT ;;
