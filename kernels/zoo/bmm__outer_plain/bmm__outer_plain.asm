    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR14 CR0 ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
group:
    SET LR13 {{ cr.heads }}.L ;;
head:
    SET LR5 {{ cr.rows }}.L ; SET LR6 LR1 ; SET LR7 CR0 ;;
row:
    SET LR8 LR6 ; SET LR9 LR2 ; SET LR10 {{ cr.depth }}.L ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    ADD LR8 LR8 {{ cr.steps }}.L ; ADD LR9 LR9 {{ cr.steps }}.H ; DEC LR10 1 ; BEQ LR10 CR1 single ;;
    MULT.RC.VE LR3 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
reduce:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR8 LR8 {{ cr.steps }}.L ; DEC LR10 1 ; BEQ LR10 CR1 drain ;;
    MULT.RC.VE LR3 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.in0 }} ; ADD LR9 LR9 {{ cr.steps }}.H ; B reduce ;;
drain:
    MULT.RC.VE LR3 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; B store ;;
single:
    MULT.RC.VE LR3 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR7 1 ; DEC LR5 1 ;;
    INC LR4 1 ;;
    BNE LR7 LR12 row_next ;;
    SET LR7 CR0 ; INC LR6 1 ;;
row_next:
    BNE LR5 CR0 row ;;
    ADD LR1 LR1 {{ cr.headstep }} ; INC LR3 64 ; DEC LR13 1 ;;
    BLT.S LR3 LR12 head_next ;;
    SET LR3 CR0 ; INC LR2 1 ;;
head_next:
    BNE LR13 CR0 head ;;
    ADD LR14 LR14 {{ cr.groupstep }} ; SET LR2 LR14 ;;
    BNE LR14 {{ cr.groups }} group ;;
    HALT ;;
