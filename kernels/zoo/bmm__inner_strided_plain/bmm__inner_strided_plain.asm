    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
batch:
    SET LR7 CR0 ; SET LR8 LR4 ;;
matrix_row:
    LD.MULT R0 LR8 {{ cr.in0 }} ; SET LR11 LR1 ; SET LR6 LR5 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR9 ; DEC LR6 1 ;;
    MULT.RC.VE LR9 LR6 0 LR9 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR9 ;;
    SET LR3 CR1 ;;
inner:
    MULT.RC.VE LR9 LR6 0 LR9 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; INC LR6 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR11 {{ cr.in1 }} LR9 ; BLT.S LR3 {{ lr.lastk }} inner ;;
    MULT.RC.VE LR9 LR6 0 LR9 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR2 ;;
    INC LR2 1 ; ADD LR8 LR8 {{ cr.arows }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.s0_n }} matrix_row ;;
    ADD LR1 LR1 {{ cr.s0_n }} ; INC LR0 1 ; INC LR5 64 ;;
    BLT.S LR5 LR10 next_batch ;;
    SET LR5 CR0 ; INC LR4 1 ;;
next_batch:
    BLT.S LR0 {{ lr.blast }} batch ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
transpose_row:
    SET LR7 LR4 ; SET LR8 CR0 ;;
    LD.MULT R0 LR7 {{ cr.tmp }} ;;
    MULT.EE LR5 CR1 0 LR9 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR7 1 ;;
transpose_more:
    LD.MULT R0 LR7 {{ cr.tmp }} ; INC LR8 1 ;;
    MULT.EE LR5 CR1 0 LR9 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR7 1 ; BLT.S LR8 {{ cr.mlast }} transpose_more ;;
    LD.MULT R0 LR2 {{ cr.bias }} ;;
    MULT.VE LR9 CR1 0 LR9 {{ cr.tail }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; ADD LR4 LR4 {{ cr.s0_n }} ; INC LR6 1 ;;
    BLT.S LR6 {{ lr.blast }} transpose_row ;;
    SET LR6 CR0 ; SET LR4 CR0 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.s0_n }} transpose_row ;;
    HALT ;;
