{% macro add_row(mask, prefetch, label) %}
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ mask }} {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.penultimate }} {{ label }}{% endif %} ;;
{% endmacro %}
{% if in0_d2 % 128 == 0 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% if in0_d0 * in0_d1 * ((in0_d2 + 127) // 128) > 1 %}
loop:
    {{ add_row('CR15.L', true, 'loop') }}
    {% endif %}
    {{ add_row('CR15.L', false, 'loop') }}
{% else %}
    INC LR2 128 ;;
row_loop:
    SET LR3 CR0 ;;
    {% if in0_d2 > 128 %}
chunk_loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR3 1 ; BLT.S LR3 {{ cr.chunk_end }} chunk_loop ;;
    {% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR4 {{ cr.penultimate }} row_loop ;;
{% endif %}
    HALT ;;
