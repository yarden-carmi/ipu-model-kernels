    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ;;
channel:
    SET LR9 LR8 ; SET LR2 CR0 ; SET LR10 CR0 ;;
height:
    SET LR1 LR9 ; SET LR5 CR0 ; SET LR6 CR0 ;;
width:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.masks }}.L ; ADD LR1 LR1 {{ cr.chunks }} ; INC LR6 1 ;;
    INC LR5 1 ; BEQ LR6 {{ cr.width }} last_store ;;
    BLT.S LR5 {{ cr.lanes }} width ;;
    LD.MULT R0 LR7 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR5 CR0 ;;
    INC LR7 1 ; B width ;;
last_store:
    LD.MULT R0 LR7 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR2 1 ; INC LR10 1 ;;
    INC LR7 1 ;;
    BLT.S LR2 {{ cr.lanes }} no_wrap ;;
    SET LR2 CR0 ; INC LR9 1 ;;
no_wrap:
    BLT.S LR10 {{ cr.height }} height ;;
    ADD LR8 LR8 {{ cr.plane }} ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.channels }} channel ;;
    HALT ;;
