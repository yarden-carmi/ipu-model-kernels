    SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR12 2 ; INC LR14 128 ; DEC LR13 1 ;;
    INC LR14 128 ;;
row:
    SET LR7 CR0 ; SET LR15 CR0 ;;
    INC LR15 5 ;;
channel:
    SET LR8 LR10 ; SET LR3 LR11 ; SET LR9 LR12 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; SET LR6 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 12 ; INC LR7 1 ;;
block:
    SET LR4 LR8 ; SET LR5 CR0 ;;
    INC LR5 63 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
inner:
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 2 ; INC LR7 1 ; DEC LR5 1 ; BNE LR5 CR0 inner ;;
    INC LR3 1 ; DEC LR6 1 ;;
    BLT.S LR3 {{ cr.lim }} block_next ;;
    SET LR3 CR0 ; INC LR8 1 ;;
    BNE LR8 LR9 block_next ;;
    INC LR8 126 ; INC LR9 128 ;;
block_next:
    BNE LR6 CR0 block ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; DEC LR15 1 ; BNE LR15 CR0 channel ;;
    INC LR11 12 ; DEC LR14 1 ;;
    BLT.S LR11 {{ cr.lim }} row_next ;;
    DEC LR11 128 ; INC LR10 1 ;;
    BNE LR10 LR12 row_next ;;
    INC LR10 126 ; INC LR12 128 ;;
row_next:
    BNE LR14 CR0 row ;;
    HALT ;;
