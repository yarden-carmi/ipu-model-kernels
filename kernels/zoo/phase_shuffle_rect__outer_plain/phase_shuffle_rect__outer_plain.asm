    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    INC LR3 128 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR6 CR0 ; SET LR7 LR2 ; SET LR13 CR0 ;;
    SET LR1 LR0 ;;
height:
    SET LR8 CR0 ; SET LR9 LR5 ;;
phase_y:
    SET LR10 CR0 ; SET LR11 LR7 ;;
width:
    SET LR12 CR0 ;;
phase_x:
    ADD LR14 LR9 LR12 ; SET LR15 LR11 ;;
normalize:
    BLT.S LR14 LR3 load ;;
    DEC LR14 128 ; INC LR15 1 ; B normalize ;;
load:
    LD.MULT R0 LR15 CR2 ; SET LR3 CR0 ;;
    MULT.EE LR14 CR1 0 LR3 CR15.L CR4.L ; AGG.SUM.FIRST LR13 CR15.L ;;
    INC LR13 1 ; INC LR12 1 ; INC LR3 128 ;;
    BLT.S LR13 LR3 next_phase ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.H CR5.L CR3 LR1 ;;
    INC LR1 1 ; SET LR13 CR0 ;;
next_phase:
    BLT.S LR12 CR11 phase_x ;;
    INC LR10 1 ; ADD LR11 LR11 CR6 ;;
    BLT.S LR10 CR9 width ;;
    BEQ LR13 CR0 row_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR14.L CR5.L CR3 LR1 ;;
    INC LR1 1 ; SET LR13 CR0 ;;
row_done:
    SET LR10 CR0 ;;
    INC LR10 1 ;;
row_step:
    BEQ LR10 CR8 row_stepped ;;
    ADD LR1 LR1 CR14.H ; INC LR10 1 ; B row_step ;;
row_stepped:
    INC LR8 1 ; ADD LR9 LR9 CR11 ;;
    BLT.S LR8 CR10 phase_y ;;
    INC LR6 1 ; ADD LR7 LR7 CR6 ;;
    SET LR10 CR0 ;;
advance_row:
    INC LR10 1 ;;
    BLT.S LR10 CR9 advance_more ;;
    B advanced ;;
advance_more:
    ADD LR7 LR7 CR6 ; B advance_row ;;
advanced:
    BLT.S LR6 CR12 height ;;
    INC LR4 1 ; ADD LR5 LR5 CR7 ; ADD LR0 LR0 CR14.H ;;
    BLT.S LR4 CR8 channel ;;
    SET LR0 LR1 ; SET LR10 CR0 ;;
    INC LR10 1 ;;
batch_rewind:
    BEQ LR10 CR8 batch_rewound ;;
    SUB LR0 LR0 CR14.H ; INC LR10 1 ; B batch_rewind ;;
batch_rewound:
    SET LR2 LR7 ;;
    BLT.S LR2 CR13 batch ;;
    HALT ;;
