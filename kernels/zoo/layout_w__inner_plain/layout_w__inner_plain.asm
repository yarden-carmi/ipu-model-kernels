    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 128 ;;
    SET LR13 CR0 ;;
row:
    SET LR6 LR2 ; SET LR7 LR3 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
height_loop:
    LD.MULT R0 LR6 {{cr.in0}} ;;
    MULT.EE LR7 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR8 {{cr.one}}.L ;;
    ADD LR6 LR6 {{cr.step}} ; ADD LR7 LR7 {{cr.rem}} ;;
    BLT.S LR7 LR11 no_carry ;;
    DEC LR7 128 ; INC LR6 1 ;;
no_carry:
    INC LR8 1 ; INC LR9 1 ;;
    BLT.S LR9 {{cr.height}} more ;;
    BEQ LR9 {{cr.height}} more ;;
    ACTIVATE.QUANTIZE identity {{cr.tail2}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    BEQ CR0 CR0 next_row ;;
more:
    BNE LR8 LR11 height_loop ;;
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; SET LR8 CR0 ;;
    BEQ CR0 CR0 height_loop ;;
next_row:
    INC.MODP2 LR3 CR1 7 ; INC LR4 1 ; INC LR10 1 ;;
    BNE LR3 CR0 no_base_carry ;;
    INC LR2 1 ;;
no_base_carry:
    BLT.S LR10 {{cr.wout}} row ;;
    SET LR10 CR0 ; ADD LR12 LR12 {{cr.channelstep}} ; ADD LR13 LR13 {{cr.channelrem}} ;;
    BLT.S LR13 LR11 channel_no_carry ;;
    DEC LR13 128 ; INC LR12 1 ;;
channel_no_carry:
    SET LR2 LR12 ; SET LR3 LR13 ;;
    BLT.S LR4 {{cr.limit}} row ;;
    HALT ;;
