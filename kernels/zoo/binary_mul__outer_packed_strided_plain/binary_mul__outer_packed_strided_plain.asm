{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set dfull = cr.ds_full ~ '.L' %}
{% set P = 64 if 128 // in0_d0 >= 64 else 128 // in0_d0 %}
{% set G = (in0_d1 + P - 1) // P %}
{% set total = in0_d2 * G %}
{# Words 2-3 cancel the NX8 all-zero-row artifact: a stored all-zero row
   expands to 2^-127 in NX8 (0 in FP32), so subtracting scalar*that and
   that itself leaves -2^-127, whose scale-0 code is the code of -0. #}
{% macro prow(ds, prefetch=true, branch='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST{% if prefetch %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% endif %} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ dfull }} {{ qi }} ; ACC.SUB ;;
    MULT.VE LR9 {{ cr.eps3 }} 0 LR0 {{ dfull }} {{ qi }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qo }} {{ cr.out0 }} LR1 ; INC LR1 1 {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR1 CR0 ;;
    SET LR4 CR0 ; SET LR14 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
    MULT.VE LR14 CR0 0 LR14 {{ dfull }} {{ qi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE relu {{ dfull }} {{ qi }} {{ cr.zeros }} LR14 ;;
    LD.MULT R1 LR14 {{ cr.zeros }} ;;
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
