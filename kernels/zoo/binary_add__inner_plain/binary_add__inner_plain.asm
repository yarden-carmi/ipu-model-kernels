{% macro add(mask) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    ADD LR3 LR2 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR3 {{ cr.operand }} ; INC LR2 1 ;;
    MULT.VE LR1 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ;;
{% if in0_d2 <= 128 or in0_d2 % 128 == 0 %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if in0_d0 * in0_d1 * ((in0_d2 + 127) // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR3 LR2 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR2 {{ cr.penultimate }} loop ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; SET LR3 LR2 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% else %}
outer:
    SET LR4 {{ cr.chunks }} ; DEC LR4 1 ;;
inner:
    {{ add('CR15.L') }}
    DEC LR4 1 ; BNE LR4 CR0 inner ;;
    {{ add(cr.tail ~ '.L') }}
    BLT.S LR3 {{ cr.last_row }} outer ;;
{% endif %}
    HALT ;;
