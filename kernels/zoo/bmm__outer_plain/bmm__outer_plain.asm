    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR2 {{ cr.start_lane }} ;;
group:
    SET LR4 {{ cr.heads }} ;;
head:
    SET LR5 {{ cr.n }} ;;
column:
    SET LR6 CR0 ;;
tile:
    ADD LR7 LR0 LR6 ; SET LR8 LR1 ; SET LR9 {{ cr.k }} ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR2 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR7 LR7 {{ cr.tiles }} ; ADD LR8 LR8 {{ cr.bstride }} ; DEC LR9 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ;;
    BEQ LR9 CR0 store ;;
inner:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR3 ;;
    MULT.RC.VE LR3 LR2 0 LR3 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR7 LR7 {{ cr.tiles }} ; ADD LR8 LR8 {{ cr.bstride }} ; DEC LR9 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ; BNE LR9 CR1 inner ;;
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; INC.MODP2 LR2 CR1 7 ;;
    DEC LR5 1 ; BNE LR2 CR0 no_wrap ;;
    INC LR1 1 ;;
no_wrap:
    BNE LR5 CR0 column ;;
    ADD LR0 LR0 {{ cr.ahead }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR1 LR1 {{ cr.group_gap }} ; SET LR2 {{ cr.start_lane }} ; DEC LR11 1 ; BNE LR11 CR1 group ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    INC LR10 1 ; B tile ;;
