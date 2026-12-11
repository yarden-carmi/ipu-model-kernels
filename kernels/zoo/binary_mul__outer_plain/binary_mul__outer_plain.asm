{% set pack = [1, 128 // out0_d2] | max %}
{% set groups = out0_d3 // pack %}
{% set rem = out0_d3 % pack %}
{% macro group(tag, count) %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 {{ count }} ;;
{{ tag }}_width:
    SET LR4 LR3 ; SET LR5 CR1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% if broadcast == 'none' %}
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.transpose_masks }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR4 LR4 {{ cr.transpose_rowstep }} ;;
{% if in0_d2 > 1 %}
{{ tag }}_height:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADDBI LRD12 1 ;;
{% if broadcast == 'none' %}
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.transpose_masks }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 7 ; ADD LR4 LR4 {{ cr.transpose_rowstep }} ; INC LR5 1 ; BLT.S LR5 {{ cr.transpose_height_last }} {{ tag }}_height ;;
{% endif %}
    ADDBI LRD12 1 ;;
    DEC LR14 1 ; ADD LR3 LR3 {{ cr.transpose_step }} ; BNE LR14 CR1 {{ tag }}_width ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.transpose_masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; DEC LR2 1 ;;
batch:
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
channel:
    SET LR3 LR1 ;;
{% if broadcast != 'none' %}
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
{% endif %}
{% if groups %}
    SET LR6 CR0 ;;
group_loop:
    {{ group('full', cr.transpose_widths ~ '.L') }}
    INC LR6 1 ; BLT.S LR6 {{ cr.transpose_groups_last }} group_loop ;;
{% endif %}
{% if rem %}
    {{ group('tail', cr.transpose_widths ~ '.H') }}
{% endif %}
    ADDBI LRD10 1 ; INC LR7 1 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR7 LR14 nowrap ;;
    SET LR10 CR0 ; SET LR11 CR0 ; INC LR1 1 ;;
{% if broadcast != 'none' %}
    INC LR9 1 ;;
{% endif %}
nowrap:
    BLT.S LR7 {{ cr.transpose_channels_last }} channel ;;
    ADD LR1 LR1 {{ cr.transpose_batch_adjust }} ; INC LR8 1 ; BLT.S LR8 LR15 batch ;;
    HALT ;;
