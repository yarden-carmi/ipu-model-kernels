{# Gather one column into each output row. Input planes are packed flat. #}
{% macro gather(count, label, mask) %}
    SET LR8 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{{ label }}:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    ADDB LRD4 LR3 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    INC LR8 1 ; ADDBI LRD6 1 ; INC LR3 {{ in0_d3 % 128 }} ;;
    {% if in0_d3 // 128 %}INC LR1 {{ in0_d3 // 128 }} ;;{% endif %}
    BLT.S LR3 {{ cr.lanes }} {{ label }}_nowrap ;;
    DEC LR3 128 ; INC LR1 1 ;;
{{ label }}_nowrap:
    {% if count == 128 %}BLT.S LR8 {{ cr.lanes }} {{ label }} ;;
    {% else %}BLT.S LR8 {{ cr.height_last }} {{ label }} ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    SET LR10 CR0 ; SET LR14 CR0 ;;
plane:
    SET LR9 CR0 ; SET LR11 LR14 ; SET LR12 CR0 ;;
column:
    SET LR1 LR11 ; SET LR3 LR12 ; SET LR13 CR0 ;;
{% if in0_d2 // 128 %}
chunk:
    {{ gather(128, 'full_gather', cr.active) }}
    INC LR13 1 ;
    {% if in0_d2 // 128 > 1 %}BLT.S LR13 {{ cr.source_step }} chunk{% endif %} ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ gather(in0_d2 % 128, 'tail_gather', cr.height_tail) }}
{% endif %}
    INC LR9 1 ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.lanes }} column_nowrap ;;
    SET LR12 CR0 ; INC LR11 1 ;;
column_nowrap:
    BLT.S LR9 {{ cr.width_limit }} column ;;
    ADD LR14 LR14 {{ cr.packed_plane_rows }} ; INC LR10 1 ; BLT.S LR10 {{ cr.plane_count }} plane ;;
    HALT ;;
