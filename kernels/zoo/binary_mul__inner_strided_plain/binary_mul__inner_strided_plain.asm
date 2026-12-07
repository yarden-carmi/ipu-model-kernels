    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR3 CR0 ;;
    INC LR2 128 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR9 CR0 ;;
    INC LR9 192 ;;
    INC LR9 192 ;;
    DEC LR5 1 ;;
batch:
    SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    SET LR8 CR1 ;;
    BNE {{ cr.blocks }} LR8 multi ;;
block:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; SET LR7 CR0 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
row:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; INC LR4 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR7 1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BLT.S LR7 {{ cr.channels }} row ;;
    BEQ CR0 CR0 batch_end ;;
multi:
    SET LR6 CR0 ;;
multi_block:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR9 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR5 1 ; INC LR4 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; BLT.S LR6 {{ cr.blocks }} multi_block ;;
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.channels }} multi ;;
batch_end:
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.batches }} batch ;;
    HALT ;;
