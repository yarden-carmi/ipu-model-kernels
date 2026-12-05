    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR14 CR0 ;;
batch:
    SET LR2 CR0 ; SET LR6 LR1 ;;
    ADD LR6 LR6 {{ cr.headstep }} ;;
    ADD LR6 LR6 {{ cr.headstep }} ;;
    ADD LR6 LR6 {{ cr.headstep }} ;;
    ADD LR6 LR6 {{ cr.headstep }} ;;
head:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 LR14 ;;
    ADD LR5 LR5 LR2 ; SET LR12 CR0 ;;
    ADD LR5 LR5 LR2 ;;
    ADD LR5 LR5 LR2 ;;
    ADD LR5 LR5 LR2 ;;
row:
    SET LR8 CR0 ;;
tile:
    SET LR10 LR4 ; ADD LR11 LR6 LR8 ; SET LR9 {{ cr.sizes }}.H ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.dsizes }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR10 LR10 {{ cr.steps }}.L ; ADD LR11 LR11 {{ cr.steps }}.H ; DEC LR9 1 ;;
    BEQ LR9 CR0 finish_reduce ;;
reduce:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.dsizes }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR10 LR10 {{ cr.steps }}.L ; ADD LR11 LR11 {{ cr.steps }}.H ; DEC LR9 1 ; BNE LR9 CR1 reduce ;;
finish_reduce:
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsizes }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR3 1 ; INC LR5 16 ;;
    SET LR13 CR0 ;;
    INC LR13 64 ;;
    BLT.S LR5 LR13 row_check ;;
    SUB LR5 LR5 LR13 ; INC LR4 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.groups }} row_check ;;
    ADD LR4 LR4 {{ cr.agap }} ; SET LR12 CR0 ;;
row_check:
    BLT.S LR3 {{ cr.sizes }}.L row ;;
    INC LR2 1 ; ADD LR6 LR6 {{ cr.headstep }} ;;
    SET LR13 CR0 ;;
    INC LR13 4 ;;
    BLT.S LR2 LR13 head ;;
    ADD LR1 LR1 {{ cr.batchstep }} ; INC LR14 1 ;;
    SET LR0 CR0 ;;
    INC LR0 4 ;;
    BLT.S LR14 LR0 next_batch ;;
    HALT ;;
next_batch:
    SET LR0 CR0 ; B batch ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsizes }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; B tile ;;
