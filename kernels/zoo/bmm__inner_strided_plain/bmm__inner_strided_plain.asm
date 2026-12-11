{# Stream RHS rows while selecting a query lane from the transposed input. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR11 {{ cr.b }} ; SET LR13 CR0 ;;
batch:
    SET LR5 LR2 ; SET LR12 {{ cr.m }} ;;
row:
    SET LR6 {{ cr.ntiles }} ; SET LR7 LR3 ;;
tile:
    SET LR8 LR5 ; SET LR9 LR7 ; SET LR10 {{ cr.k }} ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR4 LR13 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.ntiles }} ; DEC LR10 1 ;;
    BEQ LR10 CR0 store ;;
inner:
    BLT.S LR4 LR14 loaded ;;
    SET LR4 CR0 ; INC LR8 1 ;;
    DEC LR4 1 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
loaded:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.ntiles }} ; DEC LR10 1 ; BNE LR10 CR1 inner ;;
store:
    DEC LR6 1 ; BNE LR6 CR1 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B next_row ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR7 1 ;;
    INC LR1 1 ; B tile ;;
next_row:
    INC LR1 1 ; ADD LR5 LR5 {{ cr.astep }} ; DEC LR12 1 ; BNE LR12 CR1 row ;;
    B next_batch ;;
next_batch:
    ADD LR13 LR13 {{ cr.k }} ; ADD LR3 LR3 {{ cr.bstep }} ; DEC LR11 1 ;;
advance:
    BLT.S LR13 {{ cr.limit128 }} batch_check ;;
    DEC LR13 128 ; INC LR2 1 ; B advance ;;
batch_check:
    BNE LR11 CR0 batch ;;
    HALT ;;
