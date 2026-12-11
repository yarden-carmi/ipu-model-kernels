{# One destination lane per source row: the transpose requires a gather. #}
{% macro gather(limit, mask, tag, count) %}
    SET LR3 LR12 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if count <= 32 %}
    SUB LR3 LR3 {{ cr.src_stride }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
{% for i in range(count) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7{% if i %} ; ADDBI LRD6 1{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }}{% endif %} ;;
{% endfor %}
{% else %}
    SET LR8 CR0 ;;
{% if tag == 'full' %}
    SET LR2 {{ cr.full }} ;; DEC LR2 3 ;;
{% endif %}
    SUB LR3 LR3 {{ cr.src_stride }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ;;
gather_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; ADD LR3 LR3 {{ cr.src_stride }} ; INC LR8 1 ; BLT.S LR8 {{ cr.loop_limit if tag == 'tail' else 'LR2' }} gather_{{ tag }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDBI LRD6 1 ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; SET LR14 CR0 ;;
batch:
    SET LR10 LR11 ; SET LR13 CR0 ; SET LR9 CR0 ;;
width:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR12 LR10 ;;
    ADDB LRD4 LR9 ; SET LR15 CR0 ;;
{% if in0_d1 // 128 %}
group:
    {{ gather(cr.full, cr.active, 'full', 128) }}
    ADD LR12 LR12 {{ cr.group_stride }} ; INC LR15 1 ; BLT.S LR15 {{ cr.full_groups }} group ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ gather(cr.loop_limit, cr.tail, 'tail', in0_d1 % 128) }}
{% endif %}
    INC LR9 1 ; INC LR13 1 ;;
    BLT.S LR9 {{ cr.full }} no_wrap ;;
    SET LR9 CR0 ; INC LR10 1 ;;
no_wrap:
    BLT.S LR13 {{ cr.width_limit }} width ;;
    ADD LR11 LR11 {{ cr.batch_stride }} ; INC LR14 1 ; BLT.S LR14 {{ cr.batches_limit }} batch ;;
    HALT ;;
