{% set chunks = (s0_k + 127) // 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR13 {{cr.slot}} ;;
row:
    SET LR2 CR0 ; SET LR7 {{cr.tiles}} ; SET LR9 CR0 ;;
    DEC LR7 1 ; DEC LR2 1 ;;
    SET LR10 LR8 ;;
res_init:
    BLT.S LR10 LR13 tile ;;
    SUB LR10 LR10 LR13 ; INC LR9 1 ; B res_init ;;
tile:
    LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ; SET LR3 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ; SET LR15 {{cr.chunks}} ;;
    DEC LR3 1 ;;
    DEC LR15 1 ;;
chunk:
    LD.MULT R0 LR3 {{cr.in0}} ; INC LR3 1 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
lane:
    MULT.RC.VE LR0 LR4 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.w}} LR0 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.last_lane}}.L lane ;;
    DEC LR15 1 ; BNE LR15 CR0 chunk ;;
    SET LR11 CR0 ; DEC LR2 1 ;;
    DEC LR11 1 ;;
residual:
    LD.MULT R0 LR9 {{cr.in1}} ;;
    MULT.EE LR10 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; AGG.SUM LR11 {{cr.one}}.L ; INC LR11 1 ;;
    ADD LR10 LR10 {{cr.res_step}}.H ; ADD LR9 LR9 {{cr.res_step}}.L ;;
res_carry:
    BLT.S LR10 LR13 res_next ;;
    SUB LR10 LR10 LR13 ; INC LR9 1 ;;
res_next:
    BLT.S LR11 {{cr.last_lane}}.H residual ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
    INC LR6 1 ; DEC LR7 1 ; BNE LR7 CR0 tile ;;
    ADD LR1 LR1 {{cr.chunks}} ; INC LR8 1 ;;
    BLT.S LR8 LR14 row ;;
    HALT ;;
