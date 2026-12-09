    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
group:
    SET LR1 LR15 ; SET LR13 {{ cr.heads }}.H ; SET LR4 {{ cr.heads }}.L ;;
head:
    SET LR5 {{ cr.n }} ;;
column:
    SET LR6 CR0 ;;
tile:
    ADD LR7 LR0 LR6 ; SET LR8 LR1 ; SET LR9 {{ cr.k }} ;;
    SET LR12 CR0 ;;
    BEQ LR13 CR0 aligned ;;
    ADD LR8 LR8 LR14 ; SET LR12 LR2 ;;
aligned:
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR12 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR9 1 ; ADD LR7 LR7 {{ cr.tiles }} ;;
    BEQ LR9 CR0 store ;;
inner:
    INC LR12 1 ; BNE LR12 {{ cr.lane_limit }} no_wrap ;;
    SET LR12 CR0 ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
no_wrap:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR12 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ; ADD LR7 LR7 {{ cr.tiles }} ; BNE LR9 CR1 inner ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ;;
    BEQ LR13 CR0 odd ;;
    SET LR13 CR0 ; ADD LR1 LR1 {{ cr.pair_stride }} ; B next_column ;;
odd:
    SET LR13 CR1 ;;
next_column:
    DEC LR5 1 ; BNE LR5 CR1 column ;;
    ADD LR0 LR0 {{ cr.ahead }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR15 LR15 {{ cr.group_stride }} ; DEC LR11 1 ; BNE LR11 CR1 group ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B tile ;;
