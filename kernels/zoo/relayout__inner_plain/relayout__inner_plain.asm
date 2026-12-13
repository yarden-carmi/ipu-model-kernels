{# Input rows run over positions; output groups contain two channels. #}
{% macro channel(label) %}
    SET LR4 LR8 ; SET LR12 CR0 ; LD.MULT R0 LR8 {{cr.in0}} ;;
{{label}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR4 LR4 {{cr.stride}} ; INC LR5 1 ; BLT.S LR5 LR13 {{label}}_notfull ; LD.MULT R0 LR4 {{cr.in0}} ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; SET LR5 LR14 ;;
{{label}}_notfull:
    INC LR12 1 ; BLT.S LR12 {{cr.spatial}} {{label}} ;;
    INC LR6 1 ; BLT.S LR6 LR11 {{label}}_nocarry ;;
    SET LR6 CR0 ; INC LR8 1 ;;
{{label}}_nocarry:
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    SET LR11 CR0 ; SET LR10 CR0 ;;
    INC LR11 127 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR13 126 ; DEC LR14 1 ; DEC LR2 1 ;;
batch:
    SET LR8 LR10 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if in0_d2 // 2 > 0 %}
group:
    SET LR5 LR14 ;;
    {{channel('first_channel')}}
    {{channel('second_channel')}}
{% if (2 * in0_d1) % 128 %}
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endif %}
    INC LR7 1 ; BLT.S LR7 {{cr.tiles}} group ;;
{% endif %}
{% if in0_d2 % 2 %}
    SET LR5 LR14 ;;
    {{channel('odd_channel')}}
{% if in0_d1 % 128 %}
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.tailcount}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% endif %}
{% if (2 * in0_d1 + 127) // 128 > (in0_d1 + 127) // 128 %}
    SET LR4 CR0 ; MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
odd_padding:
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR4 1 ; BLT.S LR4 {{cr.fullcount}} odd_padding ;;
{% endif %}
{% endif %}
    ADD LR10 LR10 {{cr.batchstride}} ; INC LR9 1 ; BLT.S LR9 {{cr.batches}} batch ;;
    HALT ;;
