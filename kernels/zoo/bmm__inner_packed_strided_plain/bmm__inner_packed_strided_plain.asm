{# Generalized packed dot product: output rows have query positions on lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR6 CR0 ; SET LR7 LR2 ;;
column:
    SET LR8 CR0 ; SET LR9 LR1 ; LD.MULT R0 LR7 {{ cr.in1 }} ;;
tile:
    SET LR10 CR0 ;;
row:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.ktail }}.L ; ADD LR9 LR9 {{ cr.achunks }} ; INC LR8 1 ;;
    INC LR10 1 ;;
    BEQ LR8 {{ cr.m }} last_row ;;
    BLT.S LR10 {{ cr.lanes }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
last_row:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR6 1 ; ADD LR7 LR7 {{ cr.achunks }} ;;
    BLT.S LR6 {{ cr.n }} column ;;
    ADD LR1 LR1 {{ cr.abatch }} ; ADD LR2 LR2 {{ cr.bbatch }} ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.groups }} batch ;;
    HALT ;;
