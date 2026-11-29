{% macro row(ds) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
{% endmacro %}
    INC LR2 128 ;;
    SET LR6 {{ cr.full }} ;;
    BNE LR6 {{ cr.tail }} plane ;;
flat:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR2 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; BLT.S LR4 {{ cr.total }} flat ;;
    HALT ;;
plane:
    SET LR3 CR0 ;;
    BEQ LR3 {{ cr.rows }} last ;;
    INC LR3 1 ;;
loop:
    {{ row(cr.full) }}
    INC LR3 1 ; BLT.S LR3 {{ cr.rows }} loop ;;
last:
    {{ row(cr.tail) }}
    INC LR5 1 ; BLT.S LR5 {{ cr.planes }} plane ;;
    HALT ;;
