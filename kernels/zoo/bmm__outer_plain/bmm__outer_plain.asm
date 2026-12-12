    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 {{ cr.outer }} ; SET LR14 CR0 ;;
outer:
    SET LR12 {{ cr.inner }} ;;
group:
    SET LR3 {{ cr.m }} ; SET LR10 CR0 ; SET LR4 LR0 ;;
row:
    SET LR6 {{ cr.ntiles }} ; SET LR11 CR0 ;;
tile:
    SET LR8 LR4 ; ADD LR9 LR1 LR11 ; SET LR7 {{ cr.k }} ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; BEQ LR7 CR1 single ;;
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.astep }} ; ADD LR9 LR9 {{ cr.ntiles }} ; DEC LR7 1 ;;
reduce:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; BEQ LR7 CR1 last ;;
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR8 LR8 {{ cr.astep }} ; ADD LR9 LR9 {{ cr.ntiles }} ; DEC LR7 1 ; B reduce ;;
last:
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
single:
    MULT.RC.VE LR14 LR10 0 LR14 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    BEQ LR6 CR1 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B next_tile ;;
store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
next_tile:
    INC LR2 1 ; INC LR11 1 ; DEC LR6 1 ; BGT.S LR6 CR1 tile ;;
    INC LR10 1 ; DEC LR3 1 ;;
    BEQ LR10 LR15 next_chunk ;;
row_continue:
    BGT.S LR3 CR0 row ;;
    ADD LR0 LR0 LR5 ; ADD LR1 LR1 {{ cr.bgroup }} ; DEC LR12 1 ; BGT.S LR12 CR1 group ;;
    ADD LR0 LR0 {{ cr.outerstep }} ; DEC LR13 1 ; BGT.S LR13 CR1 outer ;;
    HALT ;;
next_chunk:
    SET LR10 CR0 ; INC LR4 1 ; B row_continue ;;
