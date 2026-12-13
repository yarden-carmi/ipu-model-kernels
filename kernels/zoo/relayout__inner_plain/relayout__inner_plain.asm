{% if in0_d2 % 128 == 0 and in0_d1 % 16 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
copy_rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 LR14 copy_rows ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
    HALT ;;
{% else %}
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
{% macro group(n, tag) %}
    SET LR5 CR0 ; {{clear()}}
    DEC LR5 1 ;;
{% for i in range(n) %}
{% if (in0_d2-1)//128 > 0 %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
{% for j in range(((in0_d2-1)//128 - 1)//255) %}
    INC LR13 255 ;;
{% endfor %}
{% if ((in0_d2-1)//128 - 1)%255 %}
    INC LR13 {{((in0_d2-1)//128 - 1)%255}} ;;
{% endif %}
{{tag}}_{{i}}_chunks:
    {{chunk(tag ~ '_' ~ i ~ '_full', cr.fullcount)}}
    INC LR12 1 ; BLT.S LR12 LR13 {{tag}}_{{i}}_chunks ;;
{% endif %}
    {{chunk(tag ~ '_' ~ i ~ '_tail', cr.chunklast)}}
{% endfor %}
{% if (n * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if n == 16 %}{{cr.grouptail}}{% else %}{{cr.remainder}}{% endif %}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% set zeros = (16*in0_d2+127)//128 - (n*in0_d2+127)//128 %}
{% if zeros > 0 %}
    SET LR11 CR0 ; SET LR13 CR0 ;;
{% for j in range((zeros-1)//255) %}
    INC LR13 255 ;;
{% endfor %}
{% if (zeros-1)%255 %}
    INC LR13 {{(zeros-1)%255}} ;;
{% endif %}
{{tag}}_zeros:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.empty}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR11 1 ; BLT.S LR11 LR13 {{tag}}_zeros ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR2 1 ; SET LR9 CR0 ;;
plane:
{% if in0_d1 > 16 %}
    SET LR8 CR0 ;;
groups:
    {{group(16, 'full')}}
    INC LR8 1 ; BLT.S LR8 {{cr.groupslast}} groups ;;
{% endif %}
    {{group((in0_d1-1)%16+1, 'tail')}}
    INC LR9 1 ; BLT.S LR9 {{cr.planeslast}} plane ;;
    HALT ;;
{% endif %}
