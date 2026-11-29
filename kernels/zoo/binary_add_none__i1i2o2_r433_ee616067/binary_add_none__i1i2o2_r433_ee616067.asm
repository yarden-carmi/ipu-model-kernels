    INC LR12 128 ; SET LR6 CR0 ; SET LR5 CR0 ;;
batch:
    SET LR7 CR0 ; SET LR4 LR6 ;;
position:
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ;;
channel:
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ;;
    ADD LR10 LR9 LR12 ;;
    MULT.EE LR10 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ;;
    INC LR2 1 ; INC LR8 1 ; INC LR9 1 ;;
    BNE LR2 LR12 noflush ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR2 CR0 ;;
noflush:
    BLT.S LR8 {{ cr.channels }} next_channel ;;
    INC LR1 1 ; INC LR7 1 ; ADD LR4 LR4 {{ cr.patch_skip }} ;;
    BLT.S LR7 {{ cr.out0_d1 }} position ;;
    BEQ LR2 CR0 pad_start ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; SET LR2 CR0 ;;
pad_start:
    SET LR11 CR0 ;;
padding:
    BGE.S LR11 LR14 pad_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; INC LR11 1 ; B padding ;;
pad_done:
    ADD LR6 LR6 LR15 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.phases }} batch ;;
    HALT ;;
next_channel:
    BLT.S LR9 LR12 channel ;;
    SET LR9 CR0 ; INC LR4 1 ; INC LR1 1 ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT R1 LR1 {{ cr.in1 }} ; B channel ;;
