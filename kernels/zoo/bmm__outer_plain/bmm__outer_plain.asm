    SET LR14 CR0 ; SET LR15 CR0 ; SET LR1 CR0 ;;
    INC LR15 4 ;;
batch:
    SET LR2 {{ cr.start }} ; SET LR4 CR0 ;;
    INC LR4 4 ;;
head:
    SET LR5 {{ cr.n }} ;;
column:
    SET LR6 LR1 ; SET LR12 {{ cr.tiles }} ;;
tile:
    SET LR7 LR6 ; SET LR8 LR2 ; SET LR11 {{ cr.k }} ;;
    SET LR9 LR14 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR7 LR7 {{ cr.tiles }} ; DEC LR11 1 ; SET LR10 LR14 ; BEQ LR11 CR1 store ;;
reduce:
    INC LR9 4 ; INC LR10 64 ;;
    BNE LR9 LR10 load_next ;;
    SET LR9 LR14 ; INC LR8 1 ;;
load_next:
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR7 LR7 {{ cr.tiles }} ; DEC LR11 1 ; SET LR10 LR14 ; BNE LR11 CR1 reduce ;;
store:
    BEQ LR12 CR1 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR6 1 ; DEC LR12 1 ;;
    INC LR3 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; DEC LR5 1 ;;
    INC LR3 1 ; ADD LR2 LR2 {{ cr.bstride }} ;;
    BNE LR5 CR0 column ;;
    ADD LR1 LR1 {{ cr.astep }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    INC LR14 1 ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
