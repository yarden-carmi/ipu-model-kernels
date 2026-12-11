{# Transpose each spatial position by gathering one lane from each channel row. #}
{% macro gather(count, mask, tag) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_stride }} ;;
    {% if count > 1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_stride }} ; INC LR9 1 ;;
    {% if count > 2 %}
gather_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.row_stride }} ; ADDBI LRD6 1 ; INC LR9 1 ; BLT.S LR9 {% if count == 128 %}{{ cr.gather_count }}{% else %}{{ cr.tail_gather_count }}{% endif %} gather_{{ tag }} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if count > 1 %}; ADDBI LRD6 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; DEC LR1 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 LR11 ;;
    SET LR10 CR0 ; SET LR14 CR0 ;;
width:
    SUB LR3 LR8 {{ cr.row_stride }} ;;
    {% for g in range((in0_d1 + 127) // 128) %}
    {{ gather([128, in0_d1 - g * 128] | min, cr.active if (g + 1) * 128 <= in0_d1 else cr.output_tail, g) }}
    {% endfor %}
    ADDBI LRD4 1 ; INC LR14 1 ; INC LR10 1 ;;
    BLT.S LR14 {{ cr.wrap_limit }} no_wrap ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR8 1 ;;
no_wrap:
    BLT.S LR10 {{ cr.width_count }} width ;;
    ADD LR11 LR11 {{ cr.batch_stride }} ; INC LR12 1 ; BLT.S LR12 {{ cr.batches_limit }} batch ;;
    HALT ;;
