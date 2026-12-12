{# The fixed neighbouring layouts require gathering channel lanes from original rows. #}
{% macro gather(count, label, ds) %}
    SET LR4 CR0 ; SET LR12 LR1 ; LD.MULT R0 LR12 {{cr.in0}} ;;
    DEC LR4 1 ;;
{% if count == 2 %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one_ds}}.L ; INC LR4 1 ; ADD LR12 LR12 {{cr.plane_stride}} ; LD.MULT R0 LR12 {{cr.in0}} ;;
{% elif count > 2 %}
{{label}}_channel:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one_ds}}.L ; INC LR4 1 ; ADD LR12 LR12 {{cr.plane_stride}} ; LD.MULT R0 LR12 {{cr.in0}} ; BLT.S LR4 {{cr.channel_bound if count == 128 else cr.tail_bound}} {{label}}_channel ;;
{% endif %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one_ds}}.L ; INC LR4 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% macro pixels(count, label) %}
    SET LR3 CR0 ;;
{{label}}_pixel:
{% if in0_d1 // 128 %}
    SET LR8 CR0 ;;
{{label}}_block:
    {{gather(128, label ~ '_full', cr.full_ds)}}
    ADD LR1 LR1 {{cr.block_stride}} ; INC LR8 1 ; BLT.S LR8 {{cr.block_bound}} {{label}}_block ;;
    SUB LR1 LR1 {{cr.full_stride}} ;;
{% endif %}
{% if in0_d1 % 128 %}
    {% if in0_d1 // 128 %}ADD LR1 LR1 {{cr.full_stride}} ;;{% endif %}
    {{gather(in0_d1 % 128, label ~ '_tail', cr.channel_ds)}}
    {% if in0_d1 // 128 %}SUB LR1 LR1 {{cr.full_stride}} ;;{% endif %}
{% endif %}
{% if count > 1 %}
    INC LR3 1 ; BLT.S LR3 {{lr.full_width_bound if count == 128 else cr.width_tail_bound}} {{label}}_pixel ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; DEC LR2 1 ;;
batch:
    SET LR6 CR0 ;;
height:
{% if in0_d3 // 128 %}
    SET LR7 CR0 ;;
width_block:
    {{pixels(128, 'full_width')}}
    INC LR1 1 ; INC LR7 1 ; BLT.S LR7 {{lr.width_block_bound}} width_block ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{pixels(in0_d3 % 128, 'tail_width')}}
    INC LR1 1 ;;
{% endif %}
{% if in0_d2 > 1 %}    INC LR6 1 ; BLT.S LR6 {{lr.height_bound}} height ;;{% endif %}
{% if in0_d0 > 1 %}    ADD LR1 LR1 {{lr.batch_skip}} ; INC LR5 1 ; BLT.S LR5 {{lr.batch_bound}} batch ;;{% endif %}
    HALT ;;
