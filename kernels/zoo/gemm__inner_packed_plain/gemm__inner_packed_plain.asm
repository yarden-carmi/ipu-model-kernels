    SET LR0 CR0 ; SET LR5 CR0 ; SET LR10 {{cr.s0_m}} ;;
    SET LR11 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR11 ; SET LR9 {{cr.chunks}} ; LD.MULT R0 LR5 {{cr.in1}} ;;
    DEC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 {{cr.last}} ; BNE LR9 CR0 full_chunk ;;
    B prepare ;;
full_chunk:
    SET LR7 CR0 ;;
    INC LR7 127 ;;
prepare:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; DEC LR3 1 ;;
    BEQ LR7 CR0 last_lane ;;
    DEC LR7 2 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; BLT.S LR3 LR7 lane ;;
last_lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1 ;;
    BNE LR9 CR0 chunk ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; ADD LR11 LR11 {{cr.chunks}} ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
