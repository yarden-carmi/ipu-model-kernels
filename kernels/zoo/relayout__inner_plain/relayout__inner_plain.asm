{# Gather each height tile into the output row for one column. #}
{% macro tile(tag, count, mask) %}
    SET LR3 LR8 ; SET LR5 CR0 ; SET LR7 CR0 ;;
{% if count > 1 %}
    SET LR4 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ; DEC LR5 1 ;;
    INC LR4 {{count - 2}} ;;
{{tag}}_height:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.widthrows}} ; INC LR5 1 ; INC LR7 1 ; LD.MULT R0 LR3 {{cr.in0}} ; BLT.S LR7 LR4 {{tag}}_height ;;
{% else %}
    LD.MULT R0 LR3 {{cr.in0}} ; DEC LR5 1 ;;
{% endif %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ; SET LR14 CR0 ;;
    INC LR14 127 ;;
plane:
    SET LR6 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
width:
    ADD LR8 LR10 LR13 ;;
{% if in0_d2 // 128 %}
    SET LR9 CR0 ;;
height_tiles:
    {{tile('full', 128, cr.full ~ '.L')}}
    ADD LR8 LR8 {{cr.tilestep}} ; INC LR9 1 ; BLT.S LR9 {{cr.tiles}} height_tiles ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{tile('partial', in0_d2 % 128, cr.tail ~ '.L')}}
{% endif %}
    INC LR6 1 ; INC LR12 1 ; BLT.S LR6 LR14 lane_ok ;;
    SET LR6 CR0 ; INC LR13 1 ;;
lane_ok:
    BLT.S LR12 {{cr.width}} width ;;
    ADD LR10 LR10 {{cr.plane}} ; INC LR11 1 ; BLT.S LR11 {{cr.planes}} plane ;;
    HALT ;;
