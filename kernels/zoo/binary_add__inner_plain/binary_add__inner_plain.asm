{% macro fast(mask, prefetch, branch='') %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR6 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} {% endif %}{% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% set mask = cr.packed_full %}
{% if out0_d0 * out0_d1 * out0_d2 > 1 %}
fast_loop:
    {{ fast(mask, true, 'BLT.S LR1 ' ~ cr.penultimate ~ ' fast_loop') }}
{% endif %}
    {{ fast(mask, false, 'HALT') }}
