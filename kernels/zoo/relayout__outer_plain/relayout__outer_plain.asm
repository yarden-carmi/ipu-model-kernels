{# Transpose the channel lanes into packed height lanes. #}
{% macro group(tag, slots) %}
    SET LR11 CR0 ; SET LR5 CR0 ; SET LR1 CR0 ;;
    DEC LR5 1 ; INC LR1 {{slots - 1}} ;;
{{tag}}_slot:
    SET LR3 LR4 {% if in0_d2 > 32 %}; SET LR7 CR0{% endif %} ;;
{% if in0_d2 <= 32 %}
    LD.MULT R0 LR3 {{cr.in0}} ;;
{% for h in range(in0_d2) %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 {% if not loop.last %}; ADD LR3 LR3 {{cr.widthstep}} ; LD.MULT R0 LR3 {{cr.in0}}{% endif %} ;;
    BLT.S LR5 LR14 {{tag}}_no_store_{{h}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{tag}}_no_store_{{h}}:
{% endfor %}
{% else %}
{{tag}}_pixel:
    LD.MULT R0 LR3 {{cr.in0}} ;;
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.widthstep}} ; INC LR5 1 ; INC LR7 1 ;;
    BLT.S LR5 LR14 {{tag}}_no_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
{{tag}}_no_store:
    BLT.S LR7 {{cr.height}} {{tag}}_pixel ;;
{% endif %}
    ADD LR4 LR4 {{cr.blocks}} ; INC LR11 1 ; BLT.S LR11 LR1 {{tag}}_slot ;;
{% if (slots * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if tag == 'full' %}{{cr.tailds}}.H{% else %}{{cr.tailds}}.L{% endif %} {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% if tag == 'partial' %}
{% set pads = (9 * in0_d2 + 127) // 128 - (slots * in0_d2 + 127) // 128 %}
{% if pads %}
    SET LR11 CR0 ; SET LR1 CR0 ;;
{% if pads > 1 %}
    INC LR1 {{pads - 1}} ;;
{% endif %}
{{tag}}_pad:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.one}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR11 1 ; BLT.S LR11 LR1 {{tag}}_pad ;;
{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR14 CR0 ; DEC LR2 1 ;;
    INC LR14 127 ;;
batch:
    SET LR6 CR0 ; SET LR9 CR0 ; SET LR12 CR0 ;;
channel:
    ADD LR4 LR10 LR12 ; SET LR13 CR0 ;;
{% if in0_d3 // 9 %}
full_group:
    {{group('full', 9)}}
    INC LR13 1 ; BLT.S LR13 {{cr.groups}} full_group ;;
{% endif %}
{% if in0_d3 % 9 %}
    {{group('partial', in0_d3 % 9)}}
{% endif %}
    INC LR6 1 ; INC LR9 1 ; BLT.S LR6 LR14 lane_ok ;;
    SET LR6 CR0 ; INC LR12 1 ;;
lane_ok:
    BLT.S LR9 {{cr.channels}} channel ;;
    ADD LR10 LR10 {{cr.batchstep}} ; INC LR8 1 ; BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
