{# Each input row contributes a pack × out_pack tile to each output row.
   The map advances in batches of eight, enumerating x before y. #}
{% macro scatter() %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 {{ 8 - [tile, 8]|min }}
{% endmacro %}
{% set last = ((tile - 1) // 8) * 8 %}
{% set last_x = last % out_pack %}
{% set last_y = last // out_pack %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR12 {{ cr.minus_one }} ;;
plane:
    ADD LR11 LR10 {{ cr.in_groups }} ; SET LR6 {{ cr.src_lo }} ; SET LR7 {{ cr.src_hi }} ;;
    DEC LR11 1 ; SET LR13 CR0 ;;
output_row:
    SET LR1 LR10 ; SET LR4 {{ cr.dst_lo }} ; SET LR5 {{ cr.dst_hi }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR2 LR6 ; SET LR3 LR7 ; BEQ LR0 CR0 scatter_row ;;
input_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADDBI LRD2 {{ -last_y * in0_d3 - last_x }} ; ADDBI LRD4 {{ pack - last_x * out0_d2 - last_y }} ;;
scatter_row:
{% for b in range((tile + 7) // 8) %}
    {{ scatter() }}
{% if b > 0 %}
{% set dx = (b * 8) % out_pack - ((b - 1) * 8) % out_pack %}
{% set dy = (b * 8) // out_pack - ((b - 1) * 8) // out_pack %}
    ; ADDBI LRD2 {{ dy * in0_d3 + dx }} ; ADDBI LRD4 {{ dx * out0_d2 + dy }}
{% endif %}
{% if loop.last %}
    ; INC LR1 1 ; BLT.S LR1 LR11 input_row
{% endif %}
    ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; ADDBI LRD6 {{ out_pack }} ; INC LR13 1 ; BLT.S LR13 {{ cr.last_out_group }} output_row ;;
    SET LR10 LR1 ; BLT.S LR1 {{ cr.rows }} plane ;;
    HALT ;;
