{# Gather channels at each spatial location from the packed input planes; store the final lane in the gather word. #}
{% macro gather(n, label) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; INC LR6 {{[0, n - 2] | max}} ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if n > 1 %}
{{label}}:
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ; ADD LR1 LR1 {{cr.stride}} ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR5 LR6 {{label}} ;;
{% endif %}
    MULT.EE LR12 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; ADD LR1 LR1 {{cr.stride}} ; ACTIVATE.QUANTIZE identity {{cr.full if n == 128 else cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% macro group(limit, label) %}
    SET LR10 LR9 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR14 {{limit}} ;;
{{label}}_pixel:
    SET LR1 LR10 ;;
{% if in0_d1 // 128 %}
    SET LR13 CR0 ;;
{{label}}_chunk:
    {{ gather(128, label ~ '_full') }}
    INC LR13 1 ; BLT.S LR13 {{lr.chunk_limit}} {{label}}_chunk ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ gather(in0_d1 % 128, label ~ '_tail') }}
{% endif %}
    INC.MODP2 LR12 CR1 7 ;;
    BNZ LR12 {{label}}_nowrap ;;
    INC LR10 1 ;;
{{label}}_nowrap:
    INC LR11 1 ; BLT.S LR11 LR14 {{label}}_pixel ;;
    ADD LR9 LR9 {{cr.group_step}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; SET LR15 CR0 ;;
batch:
    SET LR9 LR15 ; SET LR7 CR0 ;;
{% if in0_d2 // 9 %}
group_loop:
    {{group(cr.full_pixels, 'whole')}}
    INC LR7 1 ; BLT.S LR7 {{cr.groups}} group_loop ;;
{% endif %}
{% if in0_d2 % 9 %}
    {{group(cr.partial_pixels, 'partial')}}
{% endif %}
    ADD LR15 LR15 {{cr.batch_step}} ; INC LR8 1 ; BLT.S LR8 {{cr.batch_limit}} batch ;;
    HALT ;;
