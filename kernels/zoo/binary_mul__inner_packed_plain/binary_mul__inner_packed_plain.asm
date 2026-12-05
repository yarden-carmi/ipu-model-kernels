{% macro product() -%}
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; DEC LR8 1 ; ADDBI LRD6 -1
{%- endmacro %}
{% macro chunk(label, start, count, ds) %}
    ADD LR11 LR2 {{ start }} ; SET LR10 {{ cr.plane }} ; SUB LR1 LR3 {{ cr.chunks }} ;;
{{ label }}_plane:
    SET LR14 {{ cr.full_pixels }} ; BNE LR10 CR1 {{ label }}_plane_ready ;;
    SET LR14 {{ cr.tail_pixels }} ;;
{{ label }}_plane_ready:
    SET LR5 LR0 ;;
{{ label }}_pixel:
    SET LR4 CR1 ;;
    INC LR4 1 ;;
    SET LR9 LR11 ; SET LR6 LR0 ; SET LR7 LR0 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    # Set every destination byte to the chunk size; the multiply steps down first.
    SET LR8 {{ count }} ; {% if label == 'full' %}ADDBI LRD6 127{% else %}ADDB LRD6 {{ count }}{% endif %} ;;
{% if label == 'full' %}
    ADDBI LRD6 1 ;;
{% endif %}
    BEQ LR8 CR1 {{ label }}_store ;;
{{ label }}_channel:
    {{ product() }} ; ADD LR9 LR9 {{ cr.neg_plane }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; BNE LR8 LR4 {{ label }}_channel ;;
{{ label }}_store:
    {{ product() }} ; ADD LR1 LR1 {{ cr.chunks }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    ADDBI LRD4 1 ; DEC LR14 1 ; BNE LR14 CR1 {{ label }}_pixel ;;
    INC LR11 1 ; DEC LR10 1 ; BNE LR10 CR1 {{ label }}_plane ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
{% if inner >= 128 %}
full_chunk:
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    ADD LR7 LR12 {{ cr.neg_plane }} ; SET LR13 CR0 ;;
    INC LR13 128 ;;
{{ chunk('full', 'LR7', 'LR13', cr.full_ds) }}
    ADD LR2 LR2 LR12 ; INC LR3 1 ;;
    BLT.S LR3 LR15 full_chunk ;;
{% endif %}
{% if inner % 128 %}
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR7 {{ cr.tail_config }}.H ; SET LR13 {{ cr.tail_config }}.L ;;
{{ chunk('tail', 'LR7', 'LR13', cr.tail_ds) }}
{% endif %}
    HALT ;;
