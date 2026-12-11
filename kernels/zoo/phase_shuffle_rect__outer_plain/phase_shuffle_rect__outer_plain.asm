    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    INC LR7 128 ;;
batch:
    SET LR2 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
group:
    SET LR4 CR0 ; SET LR11 CR0 ;;
column:
    ADD LR8 LR0 LR14 ; SET LR5 CR0 ;;
height:
    SET LR6 CR0 ; SET LR12 LR2 ; SET LR9 LR8 ;;
phase_y:
    ADD LR12 LR12 LR13 ;;
    SET LR10 LR12 ;;
normalize:
    BLT.S LR10 LR7 load ;;
    DEC LR10 128 ; INC LR9 1 ; B normalize ;;
load:
    LD.MULT R0 LR9 CR2 ;;
    SET LR9 CR0 ;;
    MULT.EE LR10 CR1 0 LR9 CR15.L CR4.L ; AGG.SUM.FIRST LR11 CR15.L ;;
    INC LR11 1 ; INC LR6 1 ;;
    BLT.S LR11 LR7 no_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.H CR5.L CR3 LR1 ;;
    INC LR1 1 ; SET LR11 CR0 ;;
no_full:
    SUB LR12 LR12 LR13 ; SET LR9 LR8 ;;
    ADD LR12 LR12 CR11 ;;
    BLT.S LR6 CR10 phase_y ;;
    INC LR5 1 ; ADD LR8 LR8 CR13 ;;
    BLT.S LR5 CR12 height ;;
    INC LR3 1 ; INC LR4 1 ; INC LR13 1 ;;
    BLT.S LR13 CR11 no_xadvance ;;
    SET LR13 CR0 ; ADD LR14 LR14 CR6 ;;
no_xadvance:
    BEQ LR3 CR9 group_end ;;
check_four:
    SET LR9 CR0 ;;
    INC LR9 4 ;;
    BLT.S LR4 LR9 column ;;
group_end:
    BEQ LR11 CR0 group_done ;;
    BEQ LR3 CR9 last_group ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR14.L CR5.L CR3 LR1 ;;
    INC LR1 1 ; B group_done ;;
last_group:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR14.H CR5.L CR3 LR1 ;;
    INC LR1 1 ;;
group_done:
    BLT.S LR3 CR9 group ;;
    SET LR9 CR0 ;;
pad_rows:
    BEQ LR9 LR15 channel_done ;;
    MULT.EE LR10 CR0 0 LR9 CR15.L CR4.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR10.H CR5.L CR3 LR1 ;;
    INC LR1 1 ; INC LR9 1 ; B pad_rows ;;
channel_done:
    ADD LR2 LR2 CR7 ;;
    BLT.S LR2 CR8 channel ;;
    ADD LR0 LR0 CR13 ;;
    HALT ;;
