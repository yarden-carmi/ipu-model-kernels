{% macro load() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{cr.slot}} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.blocks}} ;;
tile:
    SET LR2 LR8 ; SET LR9 {{cr.chunks}} ;;
    DEC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; DEC LR9 1 ;;
    SET LR3 CR0 ; SET LR7 CR0 ;;
    INC LR7 127 ; BNE LR9 CR0 width_full ;;
    SET LR7 CR0 ;;
    INC LR7 {{(s0_k - 1) % 128}} ;;
width_full:
    INC LR7 1 ;;
lane:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR4 1 ;;
    INC LR3 1 ;;
    BLT.S LR3 LR7 lane ;;
    BNE LR9 CR0 chunk ;;
    LD.MULT R0 LR5 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; ADD LR8 LR8 {{cr.chunks}} ; INC LR10 1 ;;
    INC LR5 1 ; BLT.S LR10 {{cr.in0_d1}} row ;;
    SET LR10 CR0 ; INC LR11 1 ;;
    BLT.S LR11 {{cr.in0_d0}} row ;;
    HALT ;;
