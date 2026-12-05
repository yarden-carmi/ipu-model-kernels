    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 {{ cr.b }} ; SET LR10 CR0 ;;
    DEC LR10 1 ;;
head:
    SET LR5 {{ cr.m }} ;;
row:
    SET LR6 LR1 ; SET LR7 LR2 ; SET LR8 CR0 ;;
    SET LR9 {{ cr.k }} ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR3 LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR9 1 ; BEQ LR9 CR1 store ;;
reduce:
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 {{ cr.rhs_stride }} ; INC LR8 1 ; BLT.S LR8 {{ cr.chunk_last }} compute ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ; SET LR8 CR0 ;;
compute:
    MULT.RC.VE LR3 LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; BNE LR9 CR1 reduce ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; ADD LR1 LR1 {{ cr.a_stride }} ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    INC LR3 64 ; BLT.S LR3 {{ cr.lanes }} next_head ;;
    SET LR3 CR0 ; INC LR2 1 ;;
next_head:
    DEC LR4 1 ; BNE LR4 CR1 head ;;
    HALT ;;
