{# Dot products are reduced directly into the output's row lanes. #}
{% macro number(r,n) %}
    SET {{r}} CR0 ;;
    {% for bit in range(n.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro chunk() %}
    LD.MULT R0 LR9 {{cr.in0}} ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ;;
    INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ; LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ;;
    INC LR8 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ;;
head_loop:
    SET LR3 CR0 ; SET LR13 CR0 ;;
column_loop:
    SET LR4 CR0 ; SET LR5 LR12 ; SET LR6 LR13 ;;
    SET LR7 CR0 ;;
lane_loop:
    SET LR8 LR6 ; SET LR9 LR5 ;;
    LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ;;
    INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; LD.MULT.CYCLIC LR8 {{cr.w}} LR0 ;;
    INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.one}}.L ;;
    {% if (k+127)//128 <= 32 %}
    {% for i in range((k+127)//128) %}{{chunk()}}{% endfor %}
    {% else %}
    {{number('LR10', (k+127)//128)}}
chunk_loop:
    {{chunk()}}
    DEC LR10 1 ; BNE LR10 CR1 chunk_loop ;;
    {% endif %}
    INC LR4 1 ; INC LR7 1 ;;
    {% set weight_stride = out0_d3 * (2 + 2*((k+127)//128)) %}
    {{number('LR11', weight_stride)}}
    ADD LR6 LR6 LR11 ;;
    {{number('LR11', n//out0_d3)}}
    BLT.S LR7 LR11 no_wrap ;;
    SET LR7 CR0 ; SET LR6 LR13 ;;
    {{number('LR11', (k+127)//128)}}
    ADD LR5 LR5 LR11 ;;
no_wrap:
    {{number('LR11', out0_d2)}}
    BLT.S LR4 LR11 lane_loop ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR3 1 ;;
    INC LR1 1 ;;
    {{number('LR11', 2+2*((k+127)//128))}}
    ADD LR13 LR13 LR11 ;;
    {{number('LR11', out0_d3)}}
    BLT.S LR3 LR11 column_loop ;;
    {{number('LR11', (out0_d2*out0_d3//n)*((k+127)//128))}}
    ADD LR12 LR12 LR11 ; INC LR2 1 ;;
    {{number('LR11', out0_d0*out0_d1)}}
    BLT.S LR2 LR11 head_loop ;;
    HALT ;;
