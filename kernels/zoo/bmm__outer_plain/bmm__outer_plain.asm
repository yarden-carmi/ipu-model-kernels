    SET LR0 CR0 ; SET LR13 CR0 ; SET LR12 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.end }}.H ; SET LR4 {{ cr.mh }}.H ;;
head:
    BLT.S LR3 LR15 head_ready ;;
    DEC LR3 128 ; INC LR2 1 ; B head ;;
head_ready:
    SET LR7 {{ cr.n }} ;;
column:
    SET LR5 CR0 ; SET LR6 {{ cr.mh }}.L ;;
tile:
    ADD LR8 LR0 LR5 ; SET LR9 LR2 ; SET LR10 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR12 ; ADD LR9 LR9 {{ cr.strides }}.L ;;
    DEC LR10 1 ; BEQ LR10 CR1 single ;;
    MULT.RC.VE LR12 LR3 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR8 LR8 {{ cr.strides }}.H ;;
    B loop_load ;;
reduce:
    MULT.RC.VE LR12 LR3 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR8 LR8 {{ cr.strides }}.H ; DEC LR10 1 ;;
loop_load:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR12 ; ADD LR9 LR9 {{ cr.strides }}.L ; BGT.S LR10 CR1 reduce ;;
last:
    MULT.RC.VE LR12 LR3 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
single:
    MULT.RC.VE LR12 LR3 0 LR12 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; INC LR5 1 ; DEC LR6 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; INC LR3 1 ; DEC LR7 1 ; BGT.S LR7 CR1 next_column ;;
    ADD LR0 LR0 {{ cr.group }}.H ; DEC LR4 1 ;;
    BNE LR4 CR0 head ;;
    ADD LR1 LR1 {{ cr.group }}.L ;;
    BLT.S LR1 {{ cr.end }}.L group ;;
    HALT ;;
next_column:
    BLT.S LR3 LR15 column ;;
    DEC LR3 128 ; INC LR2 1 ; B column ;;
