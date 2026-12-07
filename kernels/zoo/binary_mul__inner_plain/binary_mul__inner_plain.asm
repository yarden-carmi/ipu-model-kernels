    LD.MULT R0 LR0 {{ cr.const0 }} ;;
loop:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR2 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; BLT.S LR1 {{ cr.bound }} loop ;;
    HALT ;;
