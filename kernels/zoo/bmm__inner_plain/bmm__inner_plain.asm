{# Stream RHS rows, broadcasting successive scalars of each A row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR12 CR0 ; SET LR4 {{ cr.groups }} ;;
group:
    SET LR5 {{ cr.m }} ;;
row:
    SET LR6 {{ cr.ntiles }} ; SET LR15 CR0 ;;
tile:
    SET LR8 LR1 ; ADD LR10 LR2 LR15 ; SET LR9 CR0 ;;
    SET LR11 {{ cr.k }} ;;
    BEQ {{ cr.krem }} CR0 fast_start ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR11 1 ;;
    BEQ LR11 CR0 store ;;
next:
    INC LR9 1 ; ADD LR10 LR10 {{ cr.ntiles }} ;;
    INC LR12 128 ;;
    BLT.S LR9 LR12 no_wrap ;;
    SET LR9 CR0 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
no_wrap:
    DEC LR12 128 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ; BNE LR11 CR1 next ;;
    B store ;;
fast_start:
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; DEC LR9 1 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC.MODP2 LR9 CR1 7 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.ntiles }} ;;
    SET LR13 CR0 ;;
    INC LR13 126 ;;
fast_loop:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC.MODP2 LR9 CR1 7 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.ntiles }} ; DEC LR13 1 ; BNE LR13 CR1 fast_loop ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC.MODP2 LR9 CR1 7 ; DEC LR11 64 ;;
    DEC LR11 64 ;;
    BEQ LR11 CR0 store ;;
    INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.ntiles }} ;;
    SET LR13 CR0 ;;
    INC LR13 127 ;;
fast_more:
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC.MODP2 LR9 CR1 7 ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.ntiles }} ; DEC LR13 1 ; BNE LR13 CR1 fast_more ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC.MODP2 LR9 CR1 7 ; DEC LR11 64 ;;
    DEC LR11 64 ;;
    BNE LR11 CR0 fast_reload ;;
    B store ;;
fast_reload:
    INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.ntiles }} ;;
    SET LR13 CR0 ;;
    INC LR13 127 ; B fast_more ;;
store:
    BEQ LR6 CR1 last_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B stored ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
stored:
    INC LR3 1 ; INC LR15 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    ADD LR1 LR1 {{ cr.astride }} ; DEC LR5 1 ; BNE LR5 CR1 row ;;
    ADD LR2 LR2 {{ cr.bbatch }} ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
