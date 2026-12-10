    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR14 CR0 ; SET LR7 CR0 ;;
    SET LR15 CR0 ;;
head:
    SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    SET LR11 LR7 ; ADD LR9 LR3 LR10 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; DEC LR12 1 ;;
    BEQ LR12 CR0 single ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.in0 }} ; ADD LR11 LR11 {{ cr.arows }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 last ;;
reduce:
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR11 {{ cr.in0 }} ; ADD LR11 LR11 {{ cr.arows }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BNE LR12 CR0 reduce ;;
last:
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
single:
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR8 1 ; ADD LR7 LR7 LR13 ;;
normalize:
    BLT.S LR7 {{ cr.awidth }} no_chunk ;;
    SUB LR7 LR7 {{ cr.awidth }} ; INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 normalize ;;
    INC LR7 1 ; B normalize ;;
no_chunk:
    BLT.S LR8 {{ cr.m }} row ;;
    ADD LR3 LR3 {{ cr.head_b }} ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
