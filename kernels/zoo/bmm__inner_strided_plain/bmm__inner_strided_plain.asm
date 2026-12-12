    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR13 CR0 ;;
    BEQ LR15 CR0 short_row ;;
row:
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 LR12 ;;
tile:
    SET LR5 CR0 ; SET LR6 LR3 ;;
column:
    SET LR7 LR1 ; SET LR8 LR6 ; SET LR9 {{ cr.chunks }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR13 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    DEC LR9 1 ; BEQ LR9 CR1 last_first ;;
    MULT.RC.VV LR13 R0 0 LR13 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.dsfull }}.L ; INC LR7 1 ; INC LR8 1 ;;
more:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR13 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    DEC LR9 1 ; BEQ LR9 CR1 last_more ;;
    MULT.RC.VV LR13 R0 0 LR13 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.dsfull }}.L ; INC LR7 1 ; INC LR8 1 ; B more ;;
last_first:
    MULT.RC.VV LR13 R0 0 LR13 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.ktail }}.L ; B next ;;
last_more:
    MULT.RC.VV LR13 R0 0 LR13 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.ktail }}.L ;;
next:
    INC LR5 1 ; ADD LR6 LR6 {{ cr.chunks }} ; INC LR4 1 ;;
    DEC LR10 1 ; BEQ LR10 CR1 store ;;
    BLT.S LR5 LR11 column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR3 LR6 ;;
    INC LR2 1 ; B tile ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR1 LR1 {{ cr.chunks }} ; INC LR0 1 ;;
    INC LR2 1 ;;
    BLT.S LR0 {{ cr.m }} row ;;
    HALT ;;
short_row:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR10 LR12 ;;
    DEC LR5 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR13 ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
short_col:
    MULT.RC.VV LR13 R0 0 LR13 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.ktail }}.L ; INC LR5 1 ; INC LR6 1 ; DEC LR10 1 ; LD.MULT R0 LR6 {{ cr.in1 }} ; BNE LR10 CR1 short_col ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR0 1 ; ADD LR1 LR1 {{ cr.chunks }} ;;
    INC LR2 1 ; BLT.S LR0 {{ cr.m }} short_row ;;
    HALT ;;
