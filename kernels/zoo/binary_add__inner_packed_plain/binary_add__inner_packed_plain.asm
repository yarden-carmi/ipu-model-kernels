{% macro fast(prefetch, branch='') %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR6 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %}{% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
{% set pack = 128 // out0_d3 %}
{% set rows = out0_d0 * out0_d1 * ((out0_d2 + pack - 1) // pack) %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if rows > 1 %}
fast_loop:
    {{ fast(true, 'BLT.S LR1 ' ~ cr.penultimate ~ ' fast_loop') }}
{% endif %}
    {{ fast(false, 'HALT') }}
