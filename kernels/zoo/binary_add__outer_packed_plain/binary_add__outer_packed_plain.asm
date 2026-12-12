    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; SET LR6 CR0 ;;
    INC LR6 128 ;;
channel:
    SET LR1 CR0 ;;
column:
    SET LR2 LR5 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
gather:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR3 1 ;;
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.tail }}.H ; INC LR2 1 ; BLT.S LR3 {{ cr.height_last }} gather ;;
    LD.MULT R1 LR4 {{ cr.operand }} ; SET LR8 LR4 ;;
    MULT.VE LR6 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR4 1 ; INC LR1 1 ; BLT.S LR1 {{ cr.width_last }} column ;;
    SET LR5 LR2 ; INC LR7 1 ; BLT.S LR7 {{ cr.channels_last }} channel ;;
    HALT ;;
