{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{cr.minusone}} ; SET LR8 CR0 ;;
    SET LR9 {{cr.minusone}} ; SET LR10 {{cr.rows}} ; SET LR11 LR13 ;;
row:
    SET LR4 {{cr.minusone}} ; SET LR6 {{cr.tiles}} ;;
    {{load_weight()}} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; {{load_weight()}} ; SET LR2 LR8 ; SET LR7 {{cr.heads}} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{load_weight()}} ;;
head:
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 LR9 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{load_weight()}} ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{load_weight()}} ; BLT.S LR3 LR11 lane ;;
    ADD LR2 LR2 {{cr.head_stride}} ; DEC LR7 1 ; BNE LR7 CR1 head ;;
    INC LR5 1 ; DEC LR6 1 ;;
    LD.MULT.CYCLIC LR5 {{cr.in1}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    ADD LR8 LR8 {{cr.heads}} ;;
    DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
