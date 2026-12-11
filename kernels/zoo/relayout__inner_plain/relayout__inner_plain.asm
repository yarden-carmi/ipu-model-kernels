{# Stream each item from the padded input and pack its lanes into output groups. #}
{% macro group(tag, count, mask) %}
{% if in0_d2 % 128 == 0 %}
    {# Item boundaries already fall on physical rows; packing only changes group padding. #}
    SET LR8 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% if count * in0_d2 // 128 > 1 %}
row_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.full_pipe_end if tag == 'full' else cr.last_pipe_end }} row_{{ tag }} ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% else %}
    SET LR10 CR0 ; SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR14 CR1 ;;
    {% if count > 1 %}INC LR14 {{ count - 1 }} ;;{% endif %}
item_{{ tag }}:
    SET LR9 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
lane_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR3 1 ; INC LR8 1 ; INC LR9 1 ;;
    ADDBI LRD4 1 ; ADDBI LRD6 1 ; BLT.S LR8 LR13 no_store_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR8 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
no_store_{{ tag }}:
    BLT.S LR9 {{ cr.width }} more_{{ tag }} ;;
    INC LR10 1 ;;
    BLT.S LR10 LR14 item_{{ tag }} ;;
    {% if (count * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endif %}
    B end_{{ tag }} ;;
more_{{ tag }}:
    BLT.S LR3 LR13 lane_{{ tag }} ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; B lane_{{ tag }} ;;
end_{{ tag }}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    DEC LR1 1 ; DEC LR2 1 ;;
batch:
{% if in0_d1 // 16 %}
    SET LR11 CR0 ;;
full_group:
    {{ group('full', 16, cr.group_tail) }}
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.groups_full }} full_group ;;
{% endif %}
{% if in0_d1 % 16 %}
    {{ group('last', in0_d1 % 16, cr.last_tail) }}
{% if ((16 * in0_d2 + 127) // 128) > (((in0_d1 % 16) * in0_d2 + 127) // 128) %}
    SET LR11 CR0 ;;
pad_rows:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.padding_rows }} pad_rows ;;
{% endif %}
{% endif %}
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.batches }} batch ;;
    HALT ;;
