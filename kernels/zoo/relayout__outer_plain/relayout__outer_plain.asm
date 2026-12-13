{# Gather one channel across spatial rows, packing nine height rows. #}
{% macro row(count, label, ds) %}
    SET LR9 CR0 ; SET LR8 CR0 ;;
    DEC LR9 1 ; {% if count == 1 %}DEC LR8 1{% else %}INC LR8 {{count - 2}}{% endif %} ; LD.MULT R0 LR1 {{cr.in0}} ;;
{{label}}:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one}}.L ; LD.MULT R0 LR1 {{cr.in0}} ; ADD LR1 LR1 {{cr.blocks}} ; INC LR9 1 ; BLT.S LR9 LR8 {{label}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}
{% macro group(n, name) %}
{% set count = n * in0_d3 %}
{% set fullrows = count // 128 %}
{% if fullrows %}
    SET LR7 CR0 ; SET LR3 {% if n == 9 %}{{cr.fullrowlimit}}{% else %}{{cr.lastrowlimit}}{% endif %} ;;
{{name}}_rows:
{{row(128, name ~ '_elements', cr.full)}}
    INC LR7 1 ; BLT.S LR7 LR3 {{name}}_rows ;;
{% endif %}
{% if count % 128 %}
{{row(count % 128, name ~ '_tail', cr.partialtail if n != 9 else cr.packedtail)}}
{% endif %}
{% if ((9 * in0_d3 + 127) // 128) > ((count + 127) // 128) %}
    SET LR7 CR0 ;;
{{name}}_padding:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ; INC LR7 1 ; BLT.S LR7 {{lr.lastpadlimit}} {{name}}_padding ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ;;
batch:
    SET LR12 LR13 ; SET LR5 CR0 ; SET LR10 CR0 ;;
channel:
    SET LR1 LR12 ;;
{% if in0_d2 >= 9 %}
    SET LR6 CR0 ;;
groups:
{{group(9, 'full')}}
    INC LR6 1 ; BLT.S LR6 {{lr.pack_groups}} groups ;;
{% endif %}
{% if in0_d2 % 9 %}
{{group(in0_d2 % 9, 'last')}}
{% endif %}
    INC LR5 1 ; INC LR10 1 ; BLT.S LR5 {{cr.lanes}} lane_ok ;;
    SET LR5 CR0 ; INC LR12 1 ;;
lane_ok:
    BLT.S LR10 {{cr.channel_count}} channel ;;
    ADD LR13 LR13 {{cr.batchstep}} ; INC LR14 1 ; BLT.S LR14 {{lr.batches}} batch ;;
    HALT ;;
