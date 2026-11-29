{% macro row(mask) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    INC LR2 128 ; BEQ {{ cr.tail }} {{ cr.last }} uniform ;;
channel:
    SET LR5 CR0 ; BEQ {{ cr.groups }} CR0 final_row ;;
full_row:
    {{ row(cr.tail) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.groups }} full_row ;;
final_row:
    {{ row(cr.last) }}
    INC LR6 1 ; BLT.S LR6 {{ cr.channels }} channel ;;
    HALT ;;
uniform:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR4 {{ cr.rows }} uniform ;;
    HALT ;;
