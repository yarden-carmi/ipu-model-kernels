{% set tiles = (s0_n + 127) // 128 %}
{% macro loadw() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; DEC LR5 1 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; INC LR6 {{tiles}} ;;
    {{loadw()}} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; {{loadw()}} ; SET LR2 LR8 ;;
{% for h in range(in0_d1 // 2) %}
    SET LR3 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    DEC LR3 1 ;;
lane_{{h}}:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; BNE LR3 {{cr.last_lane}} lane_{{h}} ;;
{% if not loop.last %}    INC LR2 1 ;; {% endif %}
{% endfor %}
    SET LR10 LR5 ;;
    INC LR10 1 ; LD.MULT R0 LR10 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; DEC LR6 1 ;;
{% if s0_n % 128 %}    BEQ LR6 CR0 tail ;; {% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; B tile_check ;;
{% if s0_n % 128 %}
tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
{% endif %}
tile_check:
    BNE LR6 CR0 tile ;;
    INC LR8 {{in0_d1 // 2}} ; INC LR11 1 ; BLT.S LR11 {{cr.last_row}} row ;;
    HALT ;;
