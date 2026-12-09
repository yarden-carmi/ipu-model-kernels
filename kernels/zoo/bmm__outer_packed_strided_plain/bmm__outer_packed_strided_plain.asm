    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ;;
group:
    SET LR3 CR0 ; SET LR6 LR2 ;;
head:
    SET LR4 LR1 ; SET LR5 LR3 ; SET LR14 {{ cr.limits }}.L ;;
row:
    SET LR8 CR0 ;;
tile:
    SET LR9 LR4 ; ADD LR10 LR6 LR8 ; SET LR11 LR5 ;;
    SET LR12 CR0 ; SET LR13 {{ cr.k }} ;;
    INC LR12 128 ;;
    BLT.S LR11 LR12 lane_ready ;;
    SUB LR11 LR11 LR12 ; INC LR9 1 ;;
lane_ready:
    SET LR12 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR13 1 ; ADD LR10 LR10 {{ cr.strides }}.H ; INC LR12 1 ;;
    BEQ LR13 CR0 store ;;
inner:
    ADD LR11 LR11 {{ cr.limits }}.L ; BLT.S LR12 {{ cr.sizes }}.H same_a ;;
    SET LR12 CR0 ; ADD LR9 LR9 {{ cr.strides }}.L ; SUB LR11 LR11 {{ cr.width }}.H ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
same_a:
    LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR13 1 ; ADD LR10 LR10 {{ cr.strides }}.H ; INC LR12 1 ; BNE LR13 CR1 inner ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR8 1 ;;
    INC LR7 1 ;;
    BLT.S LR8 {{ cr.strides }}.H tile ;;
    ADD LR5 LR5 {{ cr.sizes }}.L ; DEC LR14 1 ;;
    BEQ LR14 CR0 next_head ;;
    BLT.S LR5 {{ cr.limits }}.L row ;;
    SUB LR5 LR5 {{ cr.limits }}.L ; ADD LR4 LR4 {{ cr.aplane }} ;;
    B row ;;
next_head:
    INC LR3 1 ; ADD LR6 LR6 {{ cr.bstep }} ;;
    BLT.S LR3 {{ cr.sizes }}.L head ;;
    ADD LR1 LR1 {{ cr.agroup }} ; ADD LR2 LR2 {{ cr.bgroup }} ; BNE LR7 LR15 group ;;
    HALT ;;
