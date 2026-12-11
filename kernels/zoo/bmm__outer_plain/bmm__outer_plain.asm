    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR13 128 ;;
head:
    SET LR6 CR0 ; SET LR7 LR1 ; SET LR8 LR2 ;;
column:
    SET LR12 CR0 ;;
tile:
    ADD LR9 LR5 LR12 ; SET LR10 LR7 ; SET LR11 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.arows }} ;;
    ADD LR10 LR10 {{ cr.bstep }} ;;
    BEQ LR11 CR1 single ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; DEC LR11 1 ;;
dot:
    LD.MULT R0 LR10 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.arows }} ;;
    BEQ LR11 CR1 last ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.bstep }} ; DEC LR11 1 ; B dot ;;
last:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR10 LR10 {{ cr.bstep }} ; B store ;;
single:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    ADD LR12 LR12 CR1 ;;
    BLT.S LR12 {{ cr.arows }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    B stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
stored:
    INC LR4 1 ;;
    BLT.S LR12 {{ cr.arows }} tile ;;
    INC LR6 1 ; INC LR8 1 ;;
    BLT.S LR8 LR13 col_check ;;
    SET LR8 CR0 ; INC LR7 1 ;;
col_check:
    BLT.S LR6 {{ cr.n }} column ;;
    SUB LR5 LR9 LR12 ; INC LR3 1 ; INC LR14 1 ;;
    INC LR5 1 ;;
    BEQ LR14 {{ cr.in1_d1 }} next_group ;;
    ADD LR2 LR2 {{ cr.n }} ;;
head_wrap:
    BLT.S LR2 LR13 pack_check ;;
    DEC LR2 128 ; INC LR1 1 ; B head_wrap ;;
pack_check:
    SET LR6 LR14 ;;
    INC.MODP2 LR6 CR0 2 ;;
    BNE LR6 CR0 head_check ;;
    BEQ LR2 CR0 head_check ;;
    SET LR2 CR0 ; INC LR1 1 ; B head_check ;;
next_group:
    SUB LR10 LR10 LR7 ; SET LR2 CR0 ; SET LR14 CR0 ;;
    ADD LR1 LR15 LR10 ;;
    SET LR15 LR1 ;;
head_check:
    BLT.S LR3 {{ cr.b }} head ;;
    HALT ;;
