    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR15 CR0 ; SET LR14 CR0 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ; SET LR2 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 {{ cr.k }} ;;
    SET LR0 LR15 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    SET LR12 CR0 ;;
    INC LR12 64 ;;
    BEQ {{ cr.k }} LR12 fast_setup ;;
    SET LR12 {{ cr.k }} ;;
    MULT.RC.VE LR2 LR0 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    INC LR0 1 ;;
    B reduce_check ;;
reduce:
    BLT.S LR0 {{ cr.agap }} load_a ;;
    SET LR0 CR0 ; INC LR11 1 ;;
load_a:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ;;
    MULT.RC.VE LR2 LR0 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    INC LR0 1 ;;
reduce_check:
    BNE LR12 CR0 reduce ;;
    B store_check ;;
fast_setup:
    DEC LR12 2 ; DEC LR0 1 ;;
    MULT.RC.VE LR2 LR0 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; ADD LR9 LR9 {{ cr.tiles }} ; INC.MODP2 LR0 CR1 7 ;;
fast_reduce:
    MULT.RC.VE LR2 LR0 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR14 ; ADD LR9 LR9 {{ cr.tiles }} ; INC.MODP2 LR0 CR1 7 ; DEC LR12 1 ; BLT.S CR1 LR12 fast_reduce ;;
    MULT.RC.VE LR2 LR0 0 LR14 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.tiles }} ; INC.MODP2 LR0 CR1 7 ;;
store_check:
    INC LR10 1 ;;
    BEQ LR10 {{ cr.tiles }} last_store ;;
full_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    SET LR2 CR0 ; B tile ;;
last_store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    INC LR8 1 ; ADD LR7 LR7 {{ cr.arows }} ;;
    BLT.S LR8 {{ cr.m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    SUB LR3 LR9 LR10 ; INC LR6 1 ;;
    INC LR3 1 ;;
    ADD LR15 LR15 {{ cr.k }} ;;
normalize:
    BLT.S LR15 {{ cr.agap }} head_next ;;
    SUB LR15 LR15 {{ cr.agap }} ; INC LR1 1 ; B normalize ;;
head_next:
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR3 LR3 LR13 ; SET LR6 CR0 ; SET LR1 CR0 ;;
    SET LR15 CR0 ; B head ;;
done:
    HALT ;;
