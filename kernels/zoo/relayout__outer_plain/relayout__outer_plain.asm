    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; DEC LR2 1 ; SET LR13 CR0 ;;
    INC LR13 128 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    ADD LR14 LR13 LR13 ;;
    INC LR15 127 ;;
batch:
    SET LR6 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
group:
    SET LR12 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
channel:
    ADD LR3 LR10 LR4 ; SET LR11 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
pixel:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.groupstride}} ; INC LR11 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
    INC LR5 1 ; BLT.S LR5 LR15 not_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR7 1 ; SET LR5 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
not_full:
    BLT.S LR11 {{cr.elements}} pixel ;;
    INC LR6 1 ; INC LR9 1 ; INC LR12 1 ;;
    BLT.S LR6 LR13 lane_ok ;;
    SET LR6 CR0 ; INC LR4 1 ;;
lane_ok:
    BGE.S LR9 {{cr.groups}} finish_group ;;
    BLT.S LR12 LR14 channel ;;
finish_group:
    BEQ LR5 CR0 pad ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR7 1 ;;
pad:
    BGE.S LR7 {{cr.outrows}} group_done ;;
    LD.MULT R0 LR10 {{cr.in0}} ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
pad_loop:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR7 1 ;;
    BLT.S LR7 {{cr.outrows}} pad_loop ;;
group_done:
    BLT.S LR9 {{cr.groups}} group ;;
    ADD LR10 LR10 {{cr.padrows}} ; INC LR8 1 ; BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
