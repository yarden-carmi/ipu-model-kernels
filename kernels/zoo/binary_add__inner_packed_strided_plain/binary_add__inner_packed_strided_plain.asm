{% macro add_row(prefetch, mask='active') %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr[mask] }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} loop{% endif %} ;;
{% endmacro %}
{% set plane = out0_d1 * out0_d2 %}
{% if plane > 128 and plane % 128 %}
group:
    SET LR2 CR0 ;;
full:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR2 {{ cr.full_chunks }} full ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ add_row(false, 'tail') }}
    INC LR1 1 ; BLT.S LR1 {{ cr.last_row }} group ;;
    HALT ;;
{% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if out0_d0 * ((plane + 127) // 128) > 1 %}
loop:
    {{ add_row(true) }}
{% endif %}
    {{ add_row(false) }}
    HALT ;;
{% endif %}
