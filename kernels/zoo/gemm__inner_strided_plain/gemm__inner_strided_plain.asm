{% macro loadw() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{cr.rows}} ;;
row:
    SET LR4 CR0 ; SET LR6 {{cr.tiles}} ;;
    DEC LR4 1 ;;
    {{loadw()}} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; {{loadw()}} ; SET LR2 LR8 ; SET LR7 {{cr.heads}} ;;
head:
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% if in0_d3 == 64 %}
{% for i in range(31) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ;;
{% endfor %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; ADD LR2 LR2 {{cr.stride}} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; DEC LR7 1 ; BNE LR7 CR1 head ;;
{% else %}
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; BLT.S LR3 {{cr.last_lane}} lane ;;
    ADD LR2 LR2 {{cr.stride}} ; DEC LR7 1 ; BNE LR7 CR1 head ;;
{% endif %}
    LD.MULT R0 LR5 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; DEC LR6 1 ;;
    BEQ LR6 CR0 last ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ; ADD LR8 LR8 {{cr.heads}} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
