    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR2 1 ;;
batch_loop:
    SET LR6 CR0 ;;
row_loop:
    SET LR7 CR0 ; SET LR8 LR1 ;;
tile_loop:
    SET LR9 CR0 ;;
column_loop:
    SET LR10 LR0 ; SET LR11 LR8 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR3 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.krows }} first_full ;;
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.ktail }}.L ; B dot_done ;;
first_full:
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dsfull }}.L ; INC LR10 1 ; INC LR11 1 ;;
kloop:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR3 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.krows }} full_k ;;
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.ktail }}.L ; B dot_done ;;
full_k:
    MULT.RC.VV LR3 R0 0 LR3 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.dsfull }}.L ; INC LR10 1 ; INC LR11 1 ; B kloop ;;
dot_done:
    ADD LR8 LR8 {{ cr.arows }} ; INC LR7 1 ; INC LR9 1 ;;
    BEQ LR7 {{ cr.n }} last_tile ;;
    SET LR14 CR0 ;;
    INC LR14 64 ;;
    BLT.S LR9 LR14 column_loop ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B tile_loop ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    ADD LR0 LR0 {{ cr.arows }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.m }} row_loop ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.batch }} batch_loop ;;
    HALT ;;
