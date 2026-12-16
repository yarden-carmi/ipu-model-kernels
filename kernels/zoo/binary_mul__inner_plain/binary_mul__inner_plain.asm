    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    LD.MULT R0 LR0 {{ cr.scale }} ; DEC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
loop:
    MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR0 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ; BLT.S LR1 {{ cr.last_row }} loop ;;
    HALT ;;
