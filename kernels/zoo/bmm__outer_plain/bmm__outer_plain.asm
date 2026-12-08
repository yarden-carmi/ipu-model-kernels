{# Vector rows of A are reused as the K reduction advances; B is scalar by lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR14 CR0 ;;
    INC LR14 127 ;;
batch:
    SET LR4 CR0 ;;
tile:
    SET LR5 LR1 ; SET LR6 {{ cr.n }} ; ADD LR7 LR2 LR4 ;;
column:
    ADD LR8 LR0 LR4 ; SET LR9 LR5 ; SET LR10 {{ cr.k }} ;;
    SET LR11 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; DEC LR11 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ; INC LR9 1 ;;
    MULT.RC.VE LR15 LR11 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR8 LR8 {{ cr.mc }} ; DEC LR10 1 ; INC LR11 1 ; BEQ LR10 CR1 finish ;;
reduce:
    BEQ LR11 LR14 next_block ;;
resume:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ;;
    MULT.RC.VE LR15 LR11 0 LR15 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.mc }} ; DEC LR10 1 ; INC LR11 1 ; BNE LR10 CR1 reduce ;;
finish:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; ADD LR5 LR5 {{ cr.kc }} ; DEC LR6 1 ;;
    ADD LR7 LR7 {{ cr.mc }} ; BNE LR6 CR0 column ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.mc }} tile ;;
    ADD LR0 LR0 {{ cr.astep }} ; ADD LR1 LR1 {{ cr.bstep }} ; ADD LR2 LR2 {{ cr.ostep }} ;;
    DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
next_block:
    LD.MULT R0 LR9 {{ cr.in1 }} ; SET LR11 CR0 ;;
    INC LR9 1 ; DEC LR11 1 ; B resume ;;
