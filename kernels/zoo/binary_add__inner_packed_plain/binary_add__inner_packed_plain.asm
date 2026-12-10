{% macro fast(mask, prefetch, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR6 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %}{% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% set pack = 128 // out0_d3 %}
{% set per = (out0_d2 + pack - 1) // pack %}
{% if out0_d2 % pack == 0 or per == 1 %}
{% set mask = cr.packed_full if out0_d2 % pack == 0 else cr.packed_tail %}
{% if out0_d0 * out0_d1 * per > 1 %}
fast_loop:
    {{ fast(mask, true, 'BLT.S LR1 ' ~ cr.penultimate ~ ' fast_loop') }}
{% endif %}
    {{ fast(mask, false, 'HALT') }}
{% else %}
channel:
{% if per == 2 %}
    {{ fast(cr.packed_full, true) }}
    {{ fast(cr.packed_tail, true, 'BLT.S LR1 ' ~ cr.penultimate ~ ' channel') }}
    HALT ;;
{% else %}
    SET LR2 CR0 ;;
{% if per > 1 %}
full_loop:
    {{ fast(cr.packed_full, true) }}
    INC LR2 1 ; BLT.S LR2 {{ cr.full_bound }} full_loop ;;
{% endif %}
    {{ fast(cr.packed_tail, true, 'BLT.S LR1 ' ~ cr.penultimate ~ ' channel') }}
    HALT ;;
{% endif %}
{% endif %}
