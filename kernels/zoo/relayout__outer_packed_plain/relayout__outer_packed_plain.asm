{# Gather each lane directly from the two interleaved input vectors. #}
{% macro element(lane, offset, label) %}
    ADD LR1 LR3 {{offset}} ; LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.EE {{lane}} CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ;;
    INC LR5 1 ;;
    BLT.S LR5 LR13 {{label}}_keep ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
{{label}}_keep:
{% endmacro %}

{% macro zero_row(end='') %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tailmask}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; {{end}} ;;
{% endmacro %}

{% macro group(n, label) %}
    SET LR12 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
{% if n > 1 %}
    INC LR7 {{n}} ;;
{% endif %}
{{label}}_row:
    SET LR3 LR10 ; SET LR4 CR0 ;;
    ADD LR14 LR6 {{cr.oddlane}} ; ADD LR11 LR15 {{cr.oddrow}} ;;
    BLT.S LR14 LR13 {{label}}_odd_ready ;;
    DEC LR14 128 ; INC LR11 1 ;;
{{label}}_odd_ready:
    SET LR4 LR4 ;;
{% if in0_d2 // 2 > 0 %}
{{label}}_pair:
    {{element('LR6', 'LR15', label ~ '_even')}}
    {{element('LR14', 'LR11', label ~ '_odd')}}
    ADD LR3 LR3 {{cr.stride}} ; INC LR4 1 ; BLT.S LR4 {{cr.pairs}} {{label}}_pair ;;
{% endif %}
{% if in0_d2 % 2 %}
    {{element('LR6', 'LR15', label ~ '_last')}}
{% endif %}
    INC LR6 1 ; INC LR12 1 ;;
    BLT.S LR6 LR13 {{label}}_lane_ready ;;
    SET LR6 CR0 ; INC LR15 1 ;;
{{label}}_lane_ready:
{% if n > 1 %}
    BLT.S LR12 LR7 {{label}}_row ;;
{% endif %}
{% if (n * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if n == 16 %}{{cr.full}}.H{% else %}{{cr.tailmask}}.L{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% if n != 16 %}
{% set padding = (16 * in0_d2 + 127) // 128 - (n * in0_d2 + 127) // 128 %}
{% if padding > 0 %}
{% if padding <= 32 %}
{% for i in range(padding) %}
    {{zero_row()}}
{% endfor %}
{% else %}
    SET LR7 CR0 ; SET LR12 CR0 ;;
{% for i in range((padding - 1) // 255) %}
    INC LR7 255 ;;
{% endfor %}
{% if (padding - 1) % 255 %}
    INC LR7 {{(padding - 1) % 255}} ;;
{% endif %}
{{label}}_zero:
    {{zero_row('INC LR12 1 ; BLT.S LR12 LR7 ' ~ label ~ '_zero')}}
{% endif %}
{% endif %}
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 128 ;;
batch:
    SET LR6 CR0 ; SET LR15 CR0 ; SET LR9 CR0 ;;
{% if in0_d1 // 16 %}
group_loop:
    {{group(16, 'full_group')}}
{% if in0_d1 // 16 > 1 %}
    INC LR9 1 ; BLT.S LR9 {{cr.groups}} group_loop ;;
{% endif %}
{% endif %}
{% if in0_d1 % 16 %}
    {{group(in0_d1 % 16, 'tail_group')}}
{% endif %}
    ADD LR10 LR10 {{cr.batchstride}} ; INC LR8 1 ; BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
