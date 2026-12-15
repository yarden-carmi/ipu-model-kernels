{# Gather the packed width slots into the output lane order. #}
{% macro chunk(n, ds, label) %}
    SET LR5 CR0 ;;
{% for g in range((n + 31) // 32) %}
    SET LR4 LR10 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% for j in range([32, n - g * 32] | min) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ;;
    INC LR4 {{in0_d0}} ; INC LR5 1 ;;
{% endfor %}
    INC LR3 {{(32 * in0_d0 + 127) // 128}} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR10 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR9 CR0 ;;
height:
    SET LR3 LR2 ; SET LR8 CR0 ;;
{% if in0_d2 // 128 %}
width:
    {{chunk(128, cr.full, 'full')}}
    INC LR8 1 ; BLT.S LR8 LR13 width ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{chunk(in0_d2 % 128, cr.tail, 'tail')}}
{% endif %}
    ADD LR2 LR2 {{cr.step}} ; INC LR9 1 ; BLT.S LR9 {{cr.height}} height ;;
    INC LR10 1 ; BLT.S LR10 {{cr.channels}} channel ;;
    HALT ;;
