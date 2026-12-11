{# Gather consecutive spatial positions for one channel into a packed row. #}
{% macro gather(tag, size, span, mask, branch='') %}
    ADD LR3 LR3 {{ cr.pixel_step }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR7 {{ cr.before_lane_zero }} ; ADD LR8 LR3 {{ span }} ;;
{% if size > 1 %}
{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 {{ cr.before_lane_zero }} ; ADD LR3 LR3 {{ cr.pixel_step }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BNE LR3 LR8 {{ tag }} ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; SUB LR7 LR7 {{ cr.before_lane_zero }} ; INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {{ branch }} ;;
{% endmacro %}
{% set pack = [[1,128 // in0_d3] | max, 2 + 126 * ([1,7 // in0_d3] | min)] | min %}
{% set pixels = pack * in0_d3 %}
{% set tail = ((in0_d2 - 1) % pack + 1) * in0_d3 %}
    SET LR0 CR0 ; SET LR1 CR0 ; DEC LR2 1 ;;
batch:
    SET LR12 LR1 ; SET LR10 {{ cr.in0_d1 }} ; SET LR5 CR0 ;;
    SET LR13 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
channel:
    SUB LR3 LR12 {{ cr.pixel_step }} ; SET LR9 {{ cr.groups }} ;;
{% if in0_d3 > 128 %}
height:
    SET LR14 CR0 ; INC LR14 {{ (in0_d3 - 1) // 128 }} ;;
width:
    {{ gather('full_row', 128, 'LR15', cr.full_ds ~ '.L', '; DEC LR14 1 ; BNE LR14 CR1 width') }}
    {{ gather('width_tail', (in0_d3 - 1) % 128 + 1, cr.tail_span, cr.tail_ds ~ '.L', '; DEC LR9 1 ; BNE LR9 CR1 height') }}
{% else %}
{% if in0_d2 > pack %}
group:
    {{ gather('full_group', pixels, 'LR15', cr.full_ds ~ '.H', '; DEC LR9 1 ; BNE LR9 CR1 group') }}
{% endif %}
    {{ gather('last_group', tail, cr.tail_span, cr.tail_ds ~ '.L') }}
{% endif %}
    DEC LR10 1 ; BEQ LR10 CR1 next_batch ;;
    ADDBI LRD4 1 ; INC LR13 1 ; BNE LR13 {{ cr.lane_last }} channel ;;
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR12 1 ;;
    SET LR13 CR0 ; B channel ;;
next_batch:
    ADD LR1 LR1 {{ cr.batch_stride }} ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
    HALT ;;
