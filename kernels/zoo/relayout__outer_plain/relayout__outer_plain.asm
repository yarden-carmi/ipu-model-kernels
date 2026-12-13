{% macro group(n, label) %}
    SET LR3 LR10 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    ADD LR3 LR3 LR4 ; DEC LR5 1 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{{label}}_pixel:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.full}}.H ; ADD LR3 LR3 {{cr.blocks}} ; INC LR7 1 ; INC LR5 1 ; BLT.S LR5 LR13 {{label}}_notfull ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{label}}_notfull:
    BLT.S LR7 {{cr.count4 if n == 4 else cr.counttail}} {{label}}_pixel ;;
{% if (n * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tails}}.{{'L' if n == 4 else 'H'}} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% set padding = (4 * in0_d3 + 127) // 128 - (n * in0_d3 + 127) // 128 %}
{% if padding %}
    SET LR7 CR0 ;;
{{label}}_zero:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR7 1 ; BLT.S LR7 {{lr.padding}} {{label}}_zero ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 126 ;;
batch:
    SET LR6 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
channel:
    SET LR10 LR11 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR13 126 ;;
{% if in0_d2 // 4 %}
group_loop:
    {{group(4, 'full')}}
    ADD LR10 LR10 {{cr.groupstride}} ; INC LR12 1 ; BLT.S LR12 {{cr.groups}} group_loop ;;
{% endif %}
{% if in0_d2 % 4 %}
    {{group(in0_d2 % 4, 'tail')}}
{% endif %}
    INC LR13 1 ;;
    INC LR6 1 ; INC LR9 1 ; BLT.S LR6 LR13 lane_ok ;;
    SET LR6 CR0 ; INC LR4 1 ;;
lane_ok:
    BLT.S LR9 {{cr.channels}} channel ;;
    ADD LR11 LR11 {{cr.batchstride}} ; INC LR8 1 ; BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
