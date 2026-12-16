{# Compute one channel in the input's layout, then transpose its plane. #}
{% macro chunk(label, last) %}
    LD.MULT R0 LR3 {{cr.w}} ; INC LR3 1 ; SET LR9 {{cr.minusone}} ;;
{{label}}:
    MULT.RC.VE LR0 LR9 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; ADD LR11 LR11 LR12 ; INC LR9 1 ; BLT.S LR9 {{last}} {{label}} ;;
{% endmacro %}
{% macro final_chunk(count) %}
    LD.MULT R0 LR3 {{cr.w}} ; INC LR3 1 ; SET LR9 {{cr.minusone}} ;;
{% if count > 1 %}
final_lane:
    MULT.RC.VE LR0 LR9 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; ADD LR11 LR11 LR12 ; INC LR9 1 ; BLT.S LR9 {{cr.dot_chunks}}.H final_lane ;;
{% endif %}
    MULT.RC.VE LR0 LR9 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR9 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 {{cr.minusone}} ;;
    SET LR10 CR0 ; SET LR14 CR0 ;;
batch:
    SET LR6 CR0 ; SET LR10 CR0 ;;
channel:
    SET LR5 CR0 ; SET LR8 {{cr.minusone}} ; SET LR2 LR1 ;;
calc_row:
    SET LR3 LR10 ; SET LR11 LR2 ;;
    DEC LR3 1 ; SUB LR11 LR11 LR12 ;;
    LD.MULT R0 LR3 {{cr.w}} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR11 {{cr.in0}} LR0 ; ADD LR11 LR11 LR12 ;;
{% if (k - 1) // 128 %}
    SET LR7 {{cr.dot_chunks}}.L ;;
full_chunk:
    {{chunk('full_lane', cr.one ~ '.H')}}
    DEC LR7 1 ; BNE LR7 CR0 full_chunk ;;
{% endif %}
    {{final_chunk((k - 1) % 128 + 1)}}
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR8 ; INC LR8 1 ;;
    LD.MULT R0 LR8 {{cr.tmp}} ; ADD LR11 LR8 {{cr.chunks}}.H ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.SUB ; INC LR11 1 ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.tmp}} LR11 ; ADD LR2 LR2 {{cr.width}} ; INC LR5 1 ; BLT.S LR5 {{cr.chunks}}.H calc_row ;;
    SET LR7 CR0 ;;
transpose_x:
    SET LR8 CR0 ; SET LR15 {{cr.minusone}} ; LD.MULT R0 LR8 {{cr.tmp}} ; SET LR11 {{cr.chunks}}.H ;;
    INC LR11 1 ;;
transpose_y:
    MULT.EE LR7 CR1 0 LR0 {{cr.one}}.L {{cr.qf_out0}}.L ; AGG.SUM.FIRST LR15 {{cr.one}}.L ; LD.MULT R0 LR11 {{cr.tmp}} ; INC LR8 1 ; INC LR15 1 ;;
    MULT.EE LR7 CR1 0 LR0 {{cr.one}}.L {{cr.qf_out0}}.L ; AGG.SUM LR15 {{cr.one}}.L ; LD.MULT R0 LR8 {{cr.tmp}} ; INC LR11 1 ; BLT.S LR15 {{cr.chunks}}.H transpose_y ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR4 1 ; INC LR7 1 ; BLT.S LR7 {{cr.tail}}.L transpose_x ;;
    ADD LR10 LR10 {{cr.chunks}}.L ; INC LR6 1 ; BLT.S LR6 {{cr.rows}}.L channel ;;
    ADD LR1 LR1 LR13 ; INC LR14 1 ; BLT.S LR14 {{cr.tail}}.H batch ;;
    HALT ;;
