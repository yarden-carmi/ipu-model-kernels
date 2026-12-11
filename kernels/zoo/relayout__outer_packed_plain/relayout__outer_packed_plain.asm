{% if in0_d0 == 1 %}
{# Each packed source row contains 64 consecutive height elements. #}
{% macro half(dest) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ lr.idx_hi }} ;;
    SET LR6 {{ cr.idx_lo }} ; SET LR7 {{ lr.idx_hi }} ; INC LR3 1 ;;
    {% if dest %}ADDBI LRD6 64 ;;{% endif %}
    {% for i in range(8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if i %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    DEC LR2 1 ; SET LR11 CR0 ;;
fast_channel:
    SET LR3 LR12 ; SET LR8 CR0 ;;
{% if in0_d1 // 128 %}
fast_row:
    {{ half(0) }}
    {{ half(64) }}
    INC LR2 1 ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    {% if in0_d1 // 128 > 1 %}BLT.S LR8 {{ lr.full_count }} fast_row ;;{% endif %}
{% endif %}
{% if in0_d1 % 128 %}
    {{ half(0) }}
    {% if in0_d1 % 128 > 64 %}{{ half(64) }}{% endif %}
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.height_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endif %}
    INC LR11 1 ; ADD LR12 LR12 {{ cr.batch_stride }} ;;
    BLT.S LR11 {{ cr.channels_limit }} fast_channel ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR15 CR0 ;;
batch:
    SET LR14 CR0 ; SET LR12 CR0 ;;
channel:
    SET LR3 LR12 ; SET LR13 LR12 ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 LR15 ;;
pixel:
    SET LR4 CR0 ; SET LR5 CR0 ; INC LR8 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADDB LRD4 LR11 ; INC LR9 1 ;;
    ADDBI LRD6 1 ; ADD LR11 LR11 {{ cr.batch_step }} ; BEQ LR8 {{ cr.height }} final_store ;;
    BLT.S LR11 {{ cr.lane_count }} lane_ok ;;
    DEC LR11 128 ; INC LR3 1 ;;
lane_ok:
    BNE LR9 {{ lr.row_group }} group_ok ;;
    ADD LR13 LR13 {{ cr.row_step }} ; SET LR11 LR15 ; SET LR9 CR0 ;;
    SET LR3 LR13 ;;
group_ok:
    BNE LR6 {{ cr.replicated128 }} pixel ;;
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR6 CR0 ; SET LR7 CR0 ; B pixel ;;
final_store:
    INC LR2 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.height_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR14 1 ; ADD LR12 LR12 {{ cr.batch_stride }} ;;
    BGE.S LR14 {{ cr.channels_limit }} next_batch ;;
    B channel ;;
next_batch:
    INC LR15 1 ;;
    BLT.S LR15 {{ lr.batches_limit }} batch ;;
    HALT ;;
{% endif %}
