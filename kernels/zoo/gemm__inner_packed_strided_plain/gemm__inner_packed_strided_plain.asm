    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR0 {{ cr.w }} ; INC LR1 1 ; SET LR3 CR0 ;;
channel:
    LD.MULT.CYCLIC LR1 {{ cr.w }} LR0 ; SET LR6 LR1 ; SET LR8 CR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; SET LR7 {{ cr.block_count }} ;;
reduction:
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; SET LR5 LR8 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
row:
    LD.MULT R1 LR5 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; ADD LR5 LR5 {{ cr.blocks }} ; INC LR4 1 ; BLT.S LR4 {{ cr.mloop }} row ;;
    INC LR6 1 ; INC LR8 1 ; DEC LR7 1 ; BNE LR7 CR0 reduction ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.wstride }} ;;
    INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.nlast }} channel ;;
    HALT ;;
