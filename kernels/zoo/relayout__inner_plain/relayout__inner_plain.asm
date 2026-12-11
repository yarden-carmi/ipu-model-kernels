{# Gather the packed output in channel-major, batch-minor order. #}
{% macro group(count, mask, tag) %}
    SET LR10 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR15 CR0 ; SET LR13 LR8 ;;
channel_{{ tag }}:
    SET LR3 LR13 ; SET LR9 CR0 ;;
batch_{{ tag }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR15 1 ; INC LR9 1 ;;
    ADD LR3 LR3 {{ cr.batch_stride }} ; ADDBI LRD6 1 ; BLT.S LR15 {{ cr.wrap_limit }} no_store_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR15 CR0 ;;
no_store_{{ tag }}:
    BLT.S LR9 {{ cr.in0_d0 }} batch_{{ tag }} ;;
    ADD LR13 LR13 {{ cr.row_stride }} ; INC LR10 1 {% if tag == 'full' %}; SET LR3 CR0{% endif %} ;;
    {% if tag == 'full' %}INC LR3 64 ;;{% endif %}
    BLT.S LR10 {{ count }} channel_{{ tag }} ;;
    {% if (in0_d0 * (64 if tag == 'full' else in0_d1 % 64)) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    {% if tag == 'tail' %}
    {% for p in range((in0_d0 * 64 + 127) // 128 - (in0_d0 * (in0_d1 % 64) + 127) // 128) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endfor %}
    {% endif %}
    SET LR8 LR13 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR11 CR0 ; DEC LR1 1 ;;
width:
    SET LR8 LR11 ;;
    {% if in0_d1 // 64 %}
    SET LR2 CR0 ;;
group_full:
    {{ group('LR3', cr.regular_mask, 'full') }}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.group_limit }} group_full ;;
    {% endif %}
    {% if in0_d1 % 64 %}
    {{ group(cr.tail_limit, cr.packed_tail, 'tail') }}
    {% endif %}
    ADDBI LRD4 1 ; INC LR14 1 ; INC LR12 1 ;;
    BLT.S LR14 {{ cr.wrap_limit }} no_wrap ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;
    INC LR11 1 ;;
no_wrap:
    BLT.S LR12 {{ cr.width_count }} width ;;
    HALT ;;
