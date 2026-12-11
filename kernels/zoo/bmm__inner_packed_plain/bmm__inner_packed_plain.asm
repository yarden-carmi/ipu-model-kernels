    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
head:
    SET LR6 LR1 ; SET LR7 CR0 ; SET LR8 CR0 ;;
chunk:
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; DEC LR9 1 ;;
    SET LR10 CR0 ;;
    INC LR10 125 ;;
    BNE LR7 CR0 inner ;;
    MULT.RC.VE LR2 LR9 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; INC LR9 1 ; ADD LR6 LR6 {{ cr.bstep }} ;;
inner:
    MULT.RC.VE LR2 LR9 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.in1 }} LR14 ; INC LR9 1 ; ADD LR6 LR6 {{ cr.bstep }} ; BLT.S LR9 LR10 inner ;;
    MULT.RC.VE LR2 LR9 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR9 1 ; INC LR0 1 ; INC LR7 1 ;;
    ADD LR6 LR6 {{ cr.bstep }} ; BLT.S LR7 {{ cr.chunks }} chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ;;
    INC LR3 1 ; INC LR2 64 ;;
    BLT.S LR2 LR15 next_head ;;
    SET LR2 CR0 ; INC LR1 1 ;;
next_head:
    BLT.S LR4 {{ cr.b }} head ;;
    HALT ;;
