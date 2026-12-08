{# Traverse output columns and row tiles. A's row axis is on the lanes;
   each B scalar is broadcast across the corresponding output row tile. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
    SET LR13 {{ cr.groups }} ; DEC LR7 1 ;;
group:
    SET LR5 {{ cr.heads }} ; SET LR3 LR2 ; SET LR4 CR0 ;;
head:
    SET LR11 {{ cr.n }} ;;
column:
    SET LR6 {{ cr.tiles }} ; SET LR12 LR1 ; SET LR14 LR4 ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    INC LR14 128 ;;
tile:
    SET LR8 LR12 ; SET LR9 LR3 ; SET LR10 {{ cr.k }} ;;
    SUB LR8 LR8 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.tiles }} ;;
    MULT.RC.VE LR0 LR14 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR10 1 ; BEQ LR10 CR1 store ;;
inner:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.tiles }} ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR9 LR9 {{ cr.bstride }} ;;
    MULT.RC.VE LR0 LR4 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR10 1 ; BGT.S LR10 CR1 inner ;;
store:
    BNE LR6 CR1 full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; B next_column ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; INC LR12 1 ; DEC LR6 1 ; B tile ;;
next_column:
    SET LR10 CR0 ;;
    INC LR10 127 ;;
    INC LR4 1 ; DEC LR11 1 ; BLT.S LR4 LR10 lane_ready ;;
    SET LR4 CR0 ; INC LR3 1 ;;
lane_ready:
    BGT.S LR11 CR0 column ;;
    ADD LR1 LR1 LR15 ; DEC LR5 1 ; BGT.S LR5 CR1 head ;;
    ADD LR2 LR2 {{ cr.group_rows }} ; DEC LR13 1 ; BGT.S LR13 CR1 group ;;
    HALT ;;
