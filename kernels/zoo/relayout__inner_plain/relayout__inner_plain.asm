{% macro slots(count, label, tail) %}
{% for c in range(count) %}
    SET LR3 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    DEC LR3 1 ;;
width_{{label}}_{{c}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ; BLT.S LR4 {{cr.lane_limit}} no_store_{{label}}_{{c}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
no_store_{{label}}_{{c}}:
    BLT.S LR5 {{cr.width_limit}} width_{{label}}_{{c}} ;;
    ADD LR1 LR1 {{cr.channel_stride}} ;;
{% endfor %}
{% if (count * in0_d3) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% if count < 4 %}
{% for z in range((4 * in0_d3 + 127) // 128 - (count * in0_d3 + 127) // 128) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; DEC LR2 1 ;;
batch:
    SET LR7 CR0 ;;
height:
    SET LR1 LR9 ; SET LR6 CR0 ;;
{% if in0_d1 // 4 %}
group:
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    {{slots(4, 'full', cr.group_tail)}}
    INC LR6 1 ; BLT.S LR6 {{cr.group_limit}} group ;;
{% endif %}
{% if in0_d1 % 4 %}
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    {{slots(in0_d1 % 4, 'partial', cr.partial_tail)}}
{% endif %}
    INC LR9 1 ; INC LR7 1 ; BLT.S LR7 {{cr.height_limit}} height ;;
    INC LR8 1 ; BLT.S LR8 {{cr.batch_limit}} batch ;;
    HALT ;;
