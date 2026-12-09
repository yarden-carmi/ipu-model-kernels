    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR2 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
group:
    SET LR1 LR15 ; SET LR4 {{ cr.heads }}.L ;;
head:
    SET LR5 {{ cr.n }} ;;
column:
    SET LR6 CR0 ;;
tile:
    ADD LR7 LR0 LR6 ; SET LR8 LR1 ; SET LR9 {{ cr.k }} ;;
    SET LR13 LR2 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR13 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR9 1 ; ADD LR7 LR7 {{ cr.tiles }} ;;
    BEQ LR9 CR0 store ;;
inner:
    ADD LR13 LR13 {{ cr.lane_limit }} ;;
    BLT.S LR13 LR14 no_wrap ;;
    DEC LR13 128 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
no_wrap:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR13 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; ADD LR7 LR7 {{ cr.tiles }} ; BNE LR9 CR1 inner ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; ADD LR1 LR1 {{ cr.pair_stride }} ;;
    DEC LR5 1 ; BNE LR5 CR1 column ;;
    ADD LR0 LR0 {{ cr.ahead }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    INC LR2 1 ; DEC LR11 1 ; BNE LR11 CR1 group ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B tile ;;
