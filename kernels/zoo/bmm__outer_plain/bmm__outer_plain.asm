    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR14 CR0 ;;
group:
    SET LR1 LR15 ; SET LR4 {{ cr.heads }} ;;
head:
    SET LR5 {{ cr.n }} ;;
column:
    SET LR6 CR0 ;;
tile:
    ADD LR7 LR0 LR6 ; SET LR8 LR1 ; SET LR9 {{ cr.k }} ;;
    SET LR2 LR14 ; SET LR12 CR0 ;;
    BEQ LR13 CR1 fast_init ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR2 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR9 1 ;;
    BEQ LR9 CR0 store ;;
inner:
    ADD LR7 LR7 {{ cr.tiles }} ; ADD LR2 LR2 LR13 ; INC LR12 1 ;;
lane_wrap:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ; BLT.S LR2 {{ cr.limits }}.L lane_done ;;
    SUB LR2 LR2 {{ cr.limits }}.L ; INC LR8 1 ; B lane_wrap ;;
lane_done:
    BNE LR12 {{ cr.limits }}.H load_next ;;
    SET LR12 CR0 ; SUB LR8 LR8 {{ cr.bstrides }}.H ; ADD LR8 LR8 {{ cr.bstrides }}.L ;;
    BGE.S LR2 LR14 block_done ;;
    DEC LR8 1 ;;
block_done:
    SET LR2 LR14 ;;
load_next:
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.RC.VE LR3 LR2 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; BNE LR9 CR1 inner ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; ADD LR1 LR1 {{ cr.block_stride }} ; DEC LR5 1 ; BNE LR5 CR1 column ;;
    ADD LR0 LR0 {{ cr.ahead }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    INC LR14 1 ; DEC LR11 1 ;;
    BNE LR14 {{ cr.limits }}.L group_continue ;;
    SET LR14 CR0 ; INC LR15 1 ;;
group_continue:
    BNE LR11 CR0 group ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B tile ;;
fast_init:
    SET LR12 CR0 ;;
    INC LR12 63 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR2 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ; ADD LR7 LR7 {{ cr.tiles }} ; DEC LR9 1 ; BEQ LR9 CR1 store ;;
fast_dispatch:
    INC.MODP2 LR2 CR1 6 ; BEQ LR2 LR12 fast_reload ;;
fast_loop:
    MULT.RC.VE LR3 LR2 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ; ADD LR7 LR7 {{ cr.tiles }} ; DEC LR9 1 ; BEQ LR9 CR1 store ;;
    B fast_dispatch ;;
fast_reload:
    INC LR8 1 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ; B fast_loop ;;
