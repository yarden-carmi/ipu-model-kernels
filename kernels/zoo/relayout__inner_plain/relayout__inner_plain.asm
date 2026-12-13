{# Gather in output order, preserving the source row until its lane is used. #}
{% macro group(n, label) %}
    SET LR7 CR0 ; SET LR5 CR0 ;;
{% if n > 1 %}
    SET LR4 CR0 ;;
    INC LR4 {{n}} ;;
{% endif %}
{{label}}_slot:
    SET LR1 LR3 ; SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{cr.in0}} ;;
    ADD LR1 LR1 {{cr.batchstride}} ;;
{{label}}_item:
    MULT.EE LR11 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR6 1 ;;
    INC LR5 1 ; ADD LR1 LR1 {{cr.batchstride}} ;;
    BLT.S LR5 LR13 {{label}}_not_full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
{{label}}_not_full:
    BLT.S LR6 {{cr.items}} {{label}}_item ;;
    INC LR11 1 ; INC LR7 1 ;;
    BLT.S LR11 LR13 {{label}}_lane_ok ;;
    SET LR11 CR0 ; INC LR3 1 ;;
{{label}}_lane_ok:
{% if n > 1 %}
    BLT.S LR7 LR4 {{label}}_slot ;;
{% endif %}
{% if (n * in0_d0) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if n == 32 %}{{cr.full}}.H{% else %}{{cr.tailmask}}.L{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% set padding = (32 * in0_d0 + 127) // 128 - (n * in0_d0 + 127) // 128 %}
{% if padding > 0 %}
    SET LR4 CR0 ;;
{{label}}_zero:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tailmask}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{cr.padding}} {{label}}_zero ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR13 CR0 ; SET LR10 CR0 ; DEC LR2 1 ;;
    INC LR13 128 ;;
row:
    SET LR3 LR10 ; SET LR11 CR0 ; SET LR9 CR0 ;;
{% if in0_d2 // 32 %}
group_loop:
    {{group(32, 'full_group')}}
{% if in0_d2 // 32 > 1 %}
    INC LR9 1 ; BLT.S LR9 {{cr.groups}} group_loop ;;
{% endif %}
{% endif %}
{% if in0_d2 % 32 %}
    {{group(in0_d2 % 32, 'tail_group')}}
{% endif %}
    ADD LR10 LR10 {{cr.chunks}} ; INC LR8 1 ; BLT.S LR8 {{cr.rows}} row ;;
    HALT ;;
