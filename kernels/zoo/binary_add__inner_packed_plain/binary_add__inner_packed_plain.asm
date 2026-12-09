    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR2 128 ;;
next_input:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR3 CR0 ;;
    INC LR1 1 ;;
next_row:
    MULT.RC.VE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR4 {{ cr.operand }} ; ADD LR6 LR4 CR0 ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; ADD LR3 LR3 {{ cr.step }} ; INC LR5 1 ; INC LR4 1 ; BEQ LR4 {{ cr.last_row }} end ;;
    BEQ LR5 {{ cr.plane }} next_plane ;;
    BLT.S LR3 {{ cr.pack_limit }} next_row ;;
    B next_input ;;
next_plane:
    SET LR5 CR0 ; B next_input ;;
end:
    HALT ;;
