{% if (inner + 127) // 128 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR4 LR0 CR1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
single:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR4 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.lastrow }} single ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
loop:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BEQ LR2 {{ cr.lastblock }} last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ; INC LR2 1 ; B loop ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ; INC LR3 1 ; BEQ LR3 {{ cr.lastrow }} done ;;
    SET LR2 CR0 ; B loop ;;
done:
    HALT ;;
{% endif %}
