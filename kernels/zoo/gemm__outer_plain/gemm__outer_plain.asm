{% macro group(tag) %}
    SET LR4 CR0 ; SET LR5 CR0 ;;
{{tag}}_channel:
    SET LR6 CR0 ; SET LR13 CR0 ;;
{{tag}}_batch:
    SET LR11 LR6 ; SET LR12 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{{tag}}_pixel:
    SET LR2 LR11 ; SET LR9 LR4 ; SET LR10 CR0 ;;
{{tag}}_chunk:
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.full}}.L ; INC LR7 1 ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; INC LR2 1 ; INC LR10 1{% if k <= 128 %} ; LD.MULT.CYCLIC LR9 {{cr.w}} LR0{% endif %} ;;
{% if k > 128 %}
    BLT.S LR10 {{cr.chunks}} {{tag}}_more ;;
    B {{tag}}_bias ;;
{{tag}}_more:
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L ; INC LR9 1 ; INC LR2 1 ; INC LR10 1 ;;
    BLT.S LR10 {{cr.chunks}} {{tag}}_more ;;
{{tag}}_bias:
{% endif %}
{% if k > 128 %}
    LD.MULT.CYCLIC LR9 {{cr.w}} LR0 ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.w}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; ADD LR11 LR11 {{cr.chunks}} ; INC LR12 1 ;;
    INC LR7 1 ;;
    BLT.S LR7 LR14 {{tag}}_next ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    B {{tag}}_check ;;
{{tag}}_next:
    DEC LR7 1 ;;
{{tag}}_check:
    BLT.S LR12 {{cr.xsize}} {{tag}}_pixel ;;
{% if (out0_d2 * out0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ;;
{% endif %}
    SET LR6 LR11 ; INC LR13 1 ;;
    BLT.S LR13 {{cr.outer}} {{tag}}_batch ;;
    INC LR5 1 ; ADD LR4 LR4 {{cr.coeffstep}} ;;
    BLT.S LR5 {{cr.n}} {{tag}}_channel ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    DEC LR3 1 ;;
    {{ group('full') }}
    HALT ;;
