    SET LR0 CR0 ; SET LR1 CR0 ;;
    SUB LR3 LR0 CR1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
loop:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.penultimate }} loop ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    HALT ;;
