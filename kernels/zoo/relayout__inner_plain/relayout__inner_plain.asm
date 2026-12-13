{% if in0_d2 == 1 %}
{% macro gather(count, ds) %}
    SET LR5 CR0 ;;
{% for i in range(count) %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR6 1 {% if i > 0 %}; INC LR5 1{% endif %} {% if loop.last %}; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 127 ;;
fast_plane:
    SET LR8 LR11 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    DEC LR6 1 ; LD.MULT R0 LR8 {{cr.in0}} ;;
{% if in0_d3 // 4 %}
fast_group:
    {{gather(4, cr.four)}}
    BLT.S LR6 LR13 fast_no_wrap ;;
    SET LR6 CR0 ; INC LR8 1 ;;
    DEC LR6 1 ; LD.MULT R0 LR8 {{cr.in0}} ;;
fast_no_wrap:
    INC LR9 1 ; BLT.S LR9 {{cr.widthgroups}} fast_group ;;
{% endif %}
{% if in0_d3 % 4 %}
    {{gather(in0_d3 % 4, cr.last)}}
{% endif %}
    ADD LR11 LR11 {{cr.padrows}} ; INC LR10 1 ; BLT.S LR10 {{cr.groups}} fast_plane ;;
    HALT ;;
{% else %}
{% macro group(count, tag, ds) %}
    SET LR5 CR0 ; SET LR6 LR7 ;;
    DEC LR5 1 ;;
{% for slot in range(count) %}
    SET LR3 LR8 ; SET LR4 CR0 ;;
{{tag}}_height_{{slot}}:
    LD.MULT R0 LR3 {{cr.in0}} ;;
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; ADD LR3 LR3 {{cr.groupstride}} ;;
    BLT.S LR5 LR13 {{tag}}_no_store_{{slot}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{tag}}_no_store_{{slot}}:
    INC LR4 1 ; BLT.S LR4 {{cr.rows}} {{tag}}_height_{{slot}} ;;
    INC LR6 1 ;;
{% endfor %}
{% if (count * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
    INC LR13 127 ;;
plane:
    SET LR8 LR11 ; SET LR7 CR0 ; SET LR9 CR0 ;;
{% if in0_d3 // 4 %}
width_group:
    {{group(4, 'full', cr.tail)}}
    INC LR7 4 ;;
    BLT.S LR7 LR13 no_wrap ;;
    SET LR7 CR0 ; INC LR8 1 ;;
no_wrap:
    INC LR9 1 ; BLT.S LR9 {{cr.widthgroups}} width_group ;;
{% endif %}
{% if in0_d3 % 4 %}
    {{group(in0_d3 % 4, 'remainder', cr.last)}}
{% endif %}
    ADD LR11 LR11 {{cr.padrows}} ; INC LR10 1 ; BLT.S LR10 {{cr.groups}} plane ;;
    HALT ;;
{% endif %}
