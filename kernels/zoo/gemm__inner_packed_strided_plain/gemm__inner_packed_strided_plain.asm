{% macro loadw() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{cr.minusone}} ; SET LR8 CR0 ;;
    SET LR15 {{cr.rows}} ;;
row:
    SET LR4 {{cr.minusone}} ; SET LR6 {{cr.tiles}} ; LD.MULT R0 LR8 {{cr.in0}} ;;
    {{loadw()}} ; SET LR2 LR8 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; {{loadw()}} ; SET LR7 {{cr.chunks}} ;;
    INC LR2 1 ; SET LR3 {{cr.minusone}} ;;
first_lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; BLT.S LR3 {{cr.last}} first_lane ;;
{% if s0_k // 128 <= 32 %}
{% for c in range(1, s0_k // 128) %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 {{cr.minusone}} ;;
    INC LR2 1 ;;
lane_{{c}}:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; BLT.S LR3 {{cr.last}} lane_{{c}} ;;
{% endfor %}
{% else %}
    DEC LR7 1 ; BEQ LR7 CR1 chunks_done ;;
chunk:
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 {{cr.minusone}} ;;
    INC LR2 1 ;;
lane:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; BLT.S LR3 {{cr.last}} lane ;;
    DEC LR7 1 ; BNE LR7 CR1 chunk ;;
{% endif %}
chunks_done:
    INC LR5 1 ;;
    LD.MULT R0 LR5 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; LD.MULT R0 LR8 {{cr.in0}} ; SET LR2 LR8 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; SET LR8 LR2 ; DEC LR15 1 ; BNE LR15 CR1 row ;;
    HALT ;;
