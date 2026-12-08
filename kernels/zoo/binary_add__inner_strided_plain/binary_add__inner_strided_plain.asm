{% macro finish(mask) %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR14 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR1 1 ;;
{% endmacro %}
outer:
    SET LR4 LR2 ; SET LR5 LR3 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; ADDB LRD8 LR3 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
element:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; INC LR6 1 ; ADD LR4 LR4 {{ cr.step_rows }} ; ADD LR5 LR5 {{ cr.step_lanes }} ; BEQ LR6 {{ cr.width }} last ;;
    ADDB LRD8 {{ cr.step_lanes }} ; ADDBI LRD10 1 ; BLT.S LR5 {{ cr.lanes128 }} no_carry ;;
    SUB LR5 LR5 {{ cr.lanes128 }} ; INC LR4 1 ; ADDBI LRD8 -128 ;;
no_carry:
    LD.MULT R0 LR4 {{ cr.in0 }} ; BGE.S LR11 CR0 element ;;
flush:
    {{ finish('CR15') }}
    SET LR10 CR0 ; SET LR11 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BEQ LR0 LR0 element ;;
last:
    {{ finish(cr.tail) }}
    INC LR3 1 ; INC LR7 1 ; BLT.S LR3 LR15 next ;;
    SET LR3 CR0 ; INC LR2 1 ;;
next:
    BLT.S LR7 {{ cr.height }} outer ;;
{% if out0_d1 % 256 != 0 %}
    SET LR2 CR0 ;;
clear:
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR14 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.padding_rows }} clear ;;
{% endif %}
    HALT ;;
