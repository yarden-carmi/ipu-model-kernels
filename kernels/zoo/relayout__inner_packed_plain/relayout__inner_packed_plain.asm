{# Unpack each spatial row, retaining width lanes and reordering channel rows. #}
{% macro slots(count, suffix) %}
    SET LR8 {{ cr.idx_lo }} ; SET LR9 {{ cr.idx_hi }} ;;
    {% for slot in range(count) %}
    SET LR3 LR12 ; SET LR11 CR0 ; SET LR7 {{ cr.idx_hi }} ;;
channel_{{ suffix }}_{{ slot }}:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; SET LR4 LR8 ; SET LR5 LR9 ; SET LR6 {{ cr.idx_lo }} ;;
    {% for part in range((in0_d3 + 7) // 8) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if part > 0 %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.row_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR3 LR3 {{ cr.channel_step }} ; SET LR7 {{ cr.idx_hi }} ;;
    INC LR11 1 ; BLT.S LR11 {{ cr.channel_loop_last }} channel_{{ suffix }}_{{ slot }} ;;
    {% if not loop.last %}ADDBI LRD8 {{ in0_d3 }} ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR14 CR0 ;;
batch:
    SET LR12 LR2 ; SET LR15 CR0 ;;
    {% set pack = [in0_d2, 128 // in0_d3] | min %}
    {% if in0_d2 // pack %}
group:
    {{ slots(pack, 'full') }}
    INC LR12 1 ; INC LR15 1 ; BLT.S LR15 {{ cr.group_loop_last }} group ;;
    {% endif %}
    {% if in0_d2 % pack %}
    {{ slots(in0_d2 % pack, 'tail') }}
    {% endif %}
    ADD LR2 LR2 {{ cr.actual_groups }} ; INC LR14 1 ; BLT.S LR14 {{ cr.batch_loop_last }} batch ;;
    HALT ;;
