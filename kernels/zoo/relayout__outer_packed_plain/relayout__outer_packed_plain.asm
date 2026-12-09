{% set step = 8 if in0_d1 % 8 == 0 else 4 if in0_d1 % 4 == 0 else 1 %}
{% set low = cr.index_low if step == 8 else 'CR0' %}
{% set high = cr.index_high if step == 8 else cr.index_low if step == 4 else 'CR0' %}
{% macro segment(tag, count, ds) %}
    SET LR4 CR0 ; SET LR8 {{ low }} ; SET LR9 {{ high }} ;;
element_{{ tag }}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 {{ 8 - step }} ; INC LR4 {{ step }} ; INC LR5 {{ step }} ; BLT.S LR5 LR11 advance_{{ tag }} ;;
    SET LR5 CR0 ; SET LR6 {{ low }} ; SET LR7 {{ high }} ;;
    INC LR2 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADDBI LRD8 {{ step }} ; BLT.S LR4 {{ count }} element_{{ tag }} ;;
    B store_{{ tag }} ;;
advance_{{ tag }}:
    ADDBI LRD6 {{ step }} ; ADDBI LRD8 {{ step }} ; BLT.S LR4 {{ count }} element_{{ tag }} ;;
store_{{ tag }}:
    ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 {{ low }} ; SET LR7 {{ high }} ;;
    SET LR13 CR0 ; SET LR11 {{ cr.last_lane }} ;;
    DEC LR11 {{ step }} ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
plane:
    SET LR3 CR0 ;;
channel:
{% if in0_d1 >= 128 %}
    SET LR10 CR0 ;;
full_row:
    {{ segment('full', cr.lanes, cr.active) }}
    INC LR10 1 ; BLT.S LR10 {{ cr.full_limit }} full_row ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ segment('tail', cr.tail_count, cr.tail) }}
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.channel_limit }} channel ;;
{% if (in0_d1 * in0_d2) % 128 %}
    SET LR5 CR0 ; SET LR6 {{ low }} ; SET LR7 {{ high }} ;;
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endif %}
    INC LR13 1 ; BLT.S LR13 {{ cr.plane_limit }} plane ;;
    HALT ;;
