    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
height:
    SET LR4 CR0 ; SET LR5 CR0 ;;
phase_y:
    SET LR6 CR0 ; SET LR7 LR2 ;;
width:
    SET LR8 CR0 ; SET LR9 LR5 ;;
phase_x:
    SET LR10 LR7 ; SET LR11 LR9 ; SET LR12 CR0 ;;
channel:
    BLT.S LR11 LR13 nowrap ;;
    DEC LR11 128 ; INC LR10 1 ; B channel ;;
nowrap:
    LD.MULT R0 LR10 CR2 ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L CR4.L ; AGG.SUM.FIRST LR12 CR15.L ;;
    ADD LR11 LR11 CR7 ; INC LR12 1 ;;
    BLT.S LR12 CR8 channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR14.L CR5.L CR3 LR1 ;;
    INC LR1 1 ; INC LR8 1 ; INC LR9 1 ;;
    BLT.S LR8 CR11 phase_x ;;
    INC LR6 1 ; ADD LR7 LR7 CR6 ;;
    BLT.S LR6 CR9 width ;;
    INC LR4 1 ; ADD LR5 LR5 CR11 ;;
    BLT.S LR4 CR10 phase_y ;;
    INC LR3 1 ; ADD LR2 LR2 CR13 ;;
    BLT.S LR3 CR12 height ;;
    HALT ;;
