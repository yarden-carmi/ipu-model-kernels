{% macro number(reg, value) %}
    SET {{reg}} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{reg}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{cr.minusone}} ; SET LR10 CR0 ;;
    {{number('LR15', out0_d0)}}
batch:
    SET LR11 CR0 ; SET LR12 LR10 ; SET LR6 CR0 ;;
    {{number('LR14', out0_d2)}}
channel:
    SET LR8 LR12 ;
    {{number('LR13', out0_d1)}}
element:
    SET LR4 LR11 ; SET LR2 LR8 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.one}}.L ; LD.MULT R0 LR2 {{cr.in0}} ;;
    {% if (k + 127) // 128 <= 32 %}
    {% for chunk in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.full}}.L ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.full}}.L ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    {% endfor %}
    {% else %}
    {{number('LR7', (k + 127) // 128)}}
dot:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.full}}.L ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR6 {{cr.full}}.L ; INC LR2 1 ; DEC LR7 1 ; LD.MULT R0 LR2 {{cr.in0}} ; BNE LR7 CR1 dot ;;
    {% endif %}
    SET LR8 LR2 ; INC LR6 1 ; DEC LR13 1 ;;
    {{number('LR9', 128)}}
    BLT.S LR6 LR9 no_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; SET LR6 CR0 ;;
no_store:
    BNE LR13 CR0 element ;;
    SET LR11 LR4 ; DEC LR14 1 ;;
    INC LR11 1 ; BNE LR14 CR0 channel ;;
    {% if (out0_d1*out0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ;;
    {% endif %}
    SET LR10 LR8 ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
