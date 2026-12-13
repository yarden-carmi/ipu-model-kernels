{# Repack contiguous elements into groups of nine source rows. #}
{% macro clear() %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% endmacro %}
{% macro chunk(label, count) %}
    SET LR6 CR0 ; LD.MULT R0 LR10 {{cr.in0}} ;;
    INC LR10 1 ;;
{{label}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; BLT.S LR5 {{cr.lastlane}} {{label}}_keep ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{clear()}}
{{label}}_keep:
    INC LR6 1 ; BLT.S LR6 {{count}} {{label}} ;;
{% endmacro %}
{% macro chunk64(label, finish) %}
    SET LR6 CR0 ; LD.MULT R0 LR10 {{cr.in0}} ;;
    INC LR10 1 ; DEC LR6 1 ;;
{{label}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 LR13 {{label}} ;;
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; INC LR6 1{% if finish %} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1{% endif %} ;;
{% if finish %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% endif %}
{% endmacro %}
{% macro limit(reg, value) %}
    SET {{reg}} CR0 ;;
{% for i in range(value // 255) %}
    INC {{reg}} 255 ;;
{% endfor %}
{% if value % 255 %}
    INC {{reg}} {{value % 255}} ;;
{% endif %}
{% endmacro %}
{% macro group(n, tag) %}
    SET LR5 CR0 ; {{clear()}}
    DEC LR5 1 ;;
{% for i in range(n) %}
{% if in0_d3 == 64 %}
    {{chunk64(tag ~ '_' ~ i ~ '_fast', i % 2 == 1)}}
{% else %}
{% if (in0_d3-1)//128 > 0 %}
    SET LR12 CR0 ; {{limit('LR11', (in0_d3-1)//128 - 1)}}
{{tag}}_{{i}}_chunks:
    {{chunk(tag ~ '_' ~ i ~ '_full', cr.fullcount)}}
    INC LR12 1 ; BLT.S LR12 LR11 {{tag}}_{{i}}_chunks ;;
{% endif %}
    {{chunk(tag ~ '_' ~ i ~ '_tail', cr.chunklast)}}
{% endif %}
{% endfor %}
{% if (n * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if n == 9 %}{{cr.grouptail}}{% else %}{{cr.remainder}}{% endif %}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    {{clear()}}
{% endif %}
{% set zeros = (9*in0_d3 + (-9*in0_d3)%512)//128 - (n*in0_d3+127)//128 %}
{% if zeros <= 32 %}
{% for i in range(zeros) %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.empty}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% else %}
{% if zeros > 0 %}
    SET LR12 CR0 ; {{limit('LR11', zeros - 1)}}
{{tag}}_zeros:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.empty}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR12 1 ; BLT.S LR12 LR11 {{tag}}_zeros ;;
{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ; SET LR9 CR0 ; SET LR13 CR0 ;;
    INC LR13 61 ;;
plane:
{% if in0_d2 > 9 %}
    SET LR8 CR0 ;;
groups:
    {{group(9, 'full')}}
    INC LR8 1 ; BLT.S LR8 {{cr.groupslast}} groups ;;
{% endif %}
    {{group((in0_d2-1)%9+1, 'tail')}}
    INC LR9 1 ; BLT.S LR9 {{cr.planeslast}} plane ;;
    HALT ;;
