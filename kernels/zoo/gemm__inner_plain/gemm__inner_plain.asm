    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 {{cr.tiles}} ;;
tile:
    LD.MULT R0 LR4 {{cr.w}} ; SET LR2 CR0 ; SET LR9 {{cr.chunks}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; DEC LR9 1 ; SET LR7 {{cr.width}} ;;
    INC LR2 1 ;;
    BNE LR9 CR0 ready ;;
    SET LR7 {{cr.last}} ;;
    INC LR7 1 ;;
ready:
    SET LR3 CR0 ; DEC LR7 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    INC LR4 1 ;;
    BEQ LR7 CR0 last_lane ;;
    DEC LR7 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR3 LR7 lane ;;
last_lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; BNE LR9 CR0 chunk ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    LD.MULT R0 LR5 {{cr.out0}} ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    HALT ;;
