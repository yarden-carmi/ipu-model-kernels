{% macro mac(mode) %}MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM{{mode}} LR3 {{cr.full}}.L{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR14 {{cr.in0_d0}} ; DEC LR5 1 ;;
batch:
    SET LR12 {{cr.in0_d2}} ;;
row:
    SET LR8 CR0 ;;
channel:
    SUB LR4 LR8 CR1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; SET LR3 CR0 ; SUB LR2 LR9 CR1 ;;
{% if k <= 128 %}
    DEC LR3 1 ;;
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    LD.MULT R1 LR4 {{cr.w}} ; INC LR4 1 ;;
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 1 ;;
{% if in0_d3 > 1 %}
pixel_fast:
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; INC LR3 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 1 ; BLT.S LR3 {{lr.width_fast}} pixel_fast ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ; INC LR3 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR3 {{cr.full}}.L ;;
{% else %}
pixel:
    SET LR6 LR4 ; SET LR7 {{cr.chunks}} ;;
chunk:
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 1 ;;
    LD.MULT R0 LR6 {{cr.w}} ; INC LR6 1 ;;
    {{mac('')}} ; LD.MULT R0 LR6 {{cr.w}} ; INC LR6 1 ;;
    {{mac('')}} ; DEC LR7 1 ; BNE LR7 CR1 chunk ;;
    INC LR3 1 ; BLT.S LR3 {{cr.width}} pixel ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.width_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; ADD LR8 LR8 {{cr.weight_pitch}} ; BLT.S LR8 {{cr.weight_last}} channel ;;
    ADD LR9 LR9 {{cr.row_pitch}} ; DEC LR12 1 ; BNE LR12 CR1 row ;;
    DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
