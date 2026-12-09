    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 LR12 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ;;
head:
    SET LR6 LR1 ; SET LR7 LR2 ; SET LR15 CR0 ;;
row:
    SET LR8 CR0 ;;
tile:
    SET LR9 LR6 ; ADD LR10 LR3 LR8 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR12 LR7 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR11 1 ;;
    BEQ LR11 CR0 store ;;
    BEQ {{ cr.aligned }} CR0 aligned_reduce ;;
reduce:
    ADD LR9 LR9 {{ cr.arows }}.L ; ADD LR12 LR12 {{ cr.arows }}.H ; ADD LR10 LR10 {{ cr.agap }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; BLT.S LR12 LR13 no_carry ;;
    DEC LR12 128 ; INC LR9 1 ;;
no_carry:
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ; BGT.S LR11 CR1 reduce ;;
    B store ;;
aligned_reduce:
    ADD LR9 LR9 {{ cr.arows }}.L ; ADD LR10 LR10 {{ cr.agap }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
aligned_loop:
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR11 1 ; BEQ LR11 CR1 store ; ADD LR9 LR9 {{ cr.arows }}.L ; ADD LR10 LR10 {{ cr.agap }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; B aligned_loop ;;
store:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR15 1 ;;
    BEQ LR15 {{ cr.m }} next_head ;;
    INC LR7 1 ;;
    BLT.S LR7 LR13 row ;;
    DEC LR7 128 ; INC LR6 1 ; B row ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
next_head:
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    SET LR11 {{ cr.k }} ; INC LR14 1 ;;
advance_b:
    ADD LR3 LR3 {{ cr.agap }} ; DEC LR11 1 ; BGT.S LR11 CR1 advance_b ;;
    BEQ LR14 {{ cr.out0_d1 }} next_group ;;
    ADD LR1 LR1 {{ cr.astep }}.L ; ADD LR2 LR2 {{ cr.astep }}.H ;;
    BLT.S LR2 LR13 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
next_group:
    SET LR14 CR0 ; ADD LR1 LR1 {{ cr.astep }}.L ; ADD LR2 LR2 {{ cr.astep }}.H ;;
    BLT.S LR2 CR1 head ;;
    SET LR2 CR0 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
