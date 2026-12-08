{# Stream A features as token vectors and broadcast the corresponding B feature.
   The alternate A layout makes each multiply produce up to 128 output rows,
   avoiding a horizontal reduction for each output element. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    DEC LR14 1 ;;
head:
    SET LR4 CR0 ; SET LR12 LR13 ; SET LR3 LR14 ;;
row:
    SET LR6 CR0 ;;
tile:
    ADD LR8 LR1 LR6 ; SET LR7 LR12 ; SET LR5 LR15 ;;
    SET LR9 {{ cr.k }} ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    SET LR10 CR0 ;;
    INC LR10 64 ;;
    BEQ LR9 LR10 fast_start ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 {{ cr.steps }}.L ; DEC LR9 1 ;;
advance:
    BEQ LR9 CR0 store ; INC.MODP2 LR5 CR1 7 ;;
    BNE LR5 CR0 ready ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ;;
ready:
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.steps }}.L ; DEC LR9 1 ; B advance ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ;;
    ADD LR3 LR3 {{ cr.outstep }} ; ADD LR12 LR12 {{ cr.bstep }} ;;
    BLT.S LR4 {{ cr.n }} row ;;
    ADD LR1 LR1 {{ cr.headstep }} ; ADD LR14 LR14 {{ cr.tiles }} ; ADD LR15 LR15 {{ cr.k }} ;;
    INC LR2 1 ;;
    SET LR10 CR0 ;;
    INC LR10 128 ;;
normalize:
    BLT.S LR15 LR10 normalized ;;
    DEC LR15 128 ; INC LR13 1 ; B normalize ;;
normalized:
    BLT.S LR2 {{ cr.b }} head ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B tile ;;
fast_start:
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 {{ cr.steps }}.L ; DEC LR9 1 ;;
fast_reduce:
    INC LR5 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.steps }}.L ; DEC LR9 1 ; BLT.S CR1 LR9 fast_reduce ;;
    B store ;;
