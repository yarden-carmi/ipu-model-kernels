{# A transpose: the writer places channels on lanes, the reader pixels. #}
{% macro group(tag, count) %}
{% if count // 128 %}
    SET LR11 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
{{tag}}_chunk:
    SET LR5 LR0 ;;
    DEC LR5 1 ;;
{{tag}}_pixel:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.blocks}} ; INC LR5 1 ; BLT.S LR5 LR13 {{tag}}_pixel ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR11 1 ; BLT.S LR11 {% if tag == 'full' %}{{cr.chunks}}{% else %}{{cr.tailchunks}}{% endif %} {{tag}}_chunk ;;
{% endif %}
{% if count % 128 %}
    SET LR5 CR0 ; SET LR7 CR0 {% if not count // 128 %}; LD.MULT R0 LR3 {{cr.in0}}{% endif %} ;;
    DEC LR5 1 ;
{% if count % 128 > 1 %}    INC LR7 {{count % 128 - 2}} ;{% else %}    DEC LR7 1 ;{% endif %} ;;
{{tag}}_tail:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.blocks}} ; INC LR5 1 ; BLT.S LR5 LR7 {{tag}}_tail ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if tag == 'full' %}{{cr.tailds}}.H{% else %}{{cr.tailds}}.L{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    DEC LR2 1 ; INC LR13 126 ; INC LR14 127 ;;
batch:
    SET LR6 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
channel:
    ADD LR3 LR10 LR4 ; SET LR12 CR0 ;;
{% if in0_d2 // 8 %}
full_group:
    {{group('full', 8 * in0_d3)}}
    INC LR12 1 ; BLT.S LR12 {{cr.groups}} full_group ;;
{% endif %}
{% if in0_d2 % 8 %}
    {{group('partial', (in0_d2 % 8) * in0_d3)}}
{% for i in range((8 * in0_d3 + 127) // 128 - ((in0_d2 % 8) * in0_d3 + 127) // 128) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.one}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endif %}
    INC LR6 1 ; INC LR9 1 ; BLT.S LR6 LR14 lane_ok ;;
    SET LR6 CR0 ; INC LR4 1 ;;
lane_ok:
    BLT.S LR9 {{cr.channels}} channel ;;
    ADD LR10 LR10 {{cr.batchstep}} ; INC LR8 1 ; BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
