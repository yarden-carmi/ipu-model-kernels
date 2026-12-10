{% set qi = cr.qf_in0 ~ '.L' %}
{% macro row(w, bound, ds, tag) %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.step }} ;;
    {% if w > 1 %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 ; INC LR15 1 ; ADD LR1 LR1 {{ cr.step }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    {% if w > 2 %}
pixel_{{ tag }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 ; ADDBI LRD8 1 ; INC LR15 1 ; ADD LR1 LR1 {{ cr.step }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR15 {{ bound }} pixel_{{ tag }} ;;
    {% endif %}
    {% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ qi }} ; ACC.RESHAPE LRD6 LRD8 7 {% if w > 1 %}; ADDBI LRD8 1{% endif %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SUB LR11 LR0 CR1 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;;
scale_block:
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
plane:
    SUB LR1 LR12 {{ cr.step }} ; SET LR10 CR0 ;;
    {% if in0_d2 // pack > 0 %}
row:
    {{ row(width, cr.width_pair ~ '.H', cr.valid ~ '.L', 'full') }}
    INC LR10 1 ; BLT.S LR10 {{ cr.last_row }} row ;;
    {% endif %}
    {% if in0_d2 % pack %}
    {{ row((in0_d2 % pack) * in0_d3, cr.tile_last, cr.tail ~ '.L', 'tail') }}
    {% endif %}
    ADDBI LRD6 1 ; INC LR13 1 ; INC.MODP2 LR14 CR1 7 ; BEQ LR13 {{ cr.last_channel }} done ;;
    BNE LR14 CR0 plane ;;
    INC LR12 1 ; SET LR6 CR0 ; SET LR7 CR0 ; B scale_block ;;
done:
    HALT ;;
