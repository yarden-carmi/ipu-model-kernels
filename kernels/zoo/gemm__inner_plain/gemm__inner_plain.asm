    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{cr.rows}} ; SET LR11 CR0 ;;
    INC LR11 126 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR7 {{cr.chunks}} ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; BLT.S LR3 LR11 lane ;;
    INC LR2 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 chunk ;;
    LD.MULT R0 LR5 {{cr.in1}} ; DEC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; DEC LR6 1 ;;
    INC LR5 1 ; BNE LR6 CR0 tile ;;
    SET LR8 LR2 ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
