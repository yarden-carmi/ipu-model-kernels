{% macro gather(label) %}
{% if out0_d3 == 2 * in0_d3 - 1 and in0_d3 > 1 %}
    SET LR6 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
{{label}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    MULT.EE LR4 {{cr.half}} 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; INC LR2 1 ; LD.MULT R0 LR2 {{cr.in0}} ;;
    MULT.EE LR4 {{cr.half}} 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.one}}.L ; INC LR6 1 ; BLT.S LR6 LR15 {{label}} ;;
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; INC LR2 1 ;;
{% else %}
    SET LR6 CR0 ; LD.MULT R0 LR2 {{cr.in0}} ;;
{{label}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; INC LR7 1 ; INC LR6 1 ; BLT.S LR6 {{cr.width}} {{label}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; DEC LR1 1 ;;
channel:
    SET LR2 CR0 ; SET LR8 CR0 ;;
{% if in0_d2 // 2 > 0 %}
pair:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    {{gather('first')}}
{% if out0_d3 != 2 * in0_d3 - 1 %}
    INC LR7 {{out0_d3 - in0_d3}} ;;
{% endif %}
    {{gather('second')}}
    ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR8 1 ; BLT.S LR8 {{cr.pair_limit}} pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    {{gather('last')}}
    ACTIVATE.QUANTIZE identity {{cr.single}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endif %}
    INC LR4 1 ; INC LR5 1 ; BLT.S LR5 {{cr.channel_limit}} channel ;;
    HALT ;;
