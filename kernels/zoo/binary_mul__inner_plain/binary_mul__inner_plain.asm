{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set dfull = cr.ds_full ~ '.L' %}
{% set G = 1 %}
{% set total = in0_d0 * in0_d1 * ((in0_d2 + 127) // 128) %}
{% macro prow(ds, prefetch=true, branch='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST{% if prefetch %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% endif %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR1 CR0 ;;
    SET LR4 CR0 ;;
    DEC LR1 1 ;;
zero_output:
    ACTIVATE.QUANTIZE identity {{ cr.pad_ds }}.L {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 ; BLT.S LR1 {{ cr.out_last }} zero_output ;;
    SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    DEC LR1 1 ;;
{% if total == 1 %}
    {{ prow(tail, false) }}
    HALT ;;
{% elif G == 1 %}
loop:
    {{ prow(tail, true, '; BLT.S LR2 ' ~ cr.last_row ~ ' loop') }}
    {{ prow(tail, false) }}
    HALT ;;
{% else %}
group:
    SET LR3 CR0 ;;
    {% if G - 1 <= 32 %}
    {% for i in range(G - 1) %}
    {{ prow(full) }}
    {% endfor %}
    {% else %}
fullloop:
    {{ prow(full, true, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.inner_limit ~ ' fullloop') }}
    {% endif %}
    BEQ LR4 {{ cr.outer_last }} tail_last ;;
    {{ prow(tail, true, '; INC LR4 1 ; B group') }}
tail_last:
    {{ prow(tail, false) }}
    HALT ;;
{% endif %}
