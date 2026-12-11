{# Gather height into output lanes, reading packed height groups in place. #}
{% macro group(label, count, limit) %}
{% if in0_d3 == 64 and in0_d2 <= 64 %}
    SET LR3 LR15 ; SET LR10 LR11 ; SET LR9 CR0 ;;
{% for i in range(count) %}
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    ADDB LRD4 LR10 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.width_rows }} ; ADD LR10 LR10 {{ cr.width_rem }} ;;
    ADDBI LRD6 1 ; BLT.S LR10 {{ cr.lanes }} {{ label }}_nowrap_{{ i }} ;;
    SUB LR10 LR10 {{ cr.lanes }} ; INC LR3 1 ;;
{{ label }}_nowrap_{{ i }}:
{% endfor %}
    ADD LR15 LR15 {{ cr.input_group_rows }} ;;
{% else %}
    SET LR3 LR15 ; SET LR10 LR11 ; SET LR9 CR0 ;;
{% if count < 32 %}
    INC LR9 {{ 32 - count }} ;;
{% endif %}
{{ label }}:
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    ADDB LRD4 LR10 ; INC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR3 LR3 {{ cr.width_rows }} ; ADD LR10 LR10 {{ cr.width_rem }} ;;
    ADDBI LRD6 1 ; BLT.S LR10 {{ cr.lanes }} {{ label }}_nowrap ;;
    SUB LR10 LR10 {{ cr.lanes }} ; INC LR3 1 ;;
{{ label }}_nowrap:
    BLT.S LR9 {{ limit }} {{ label }} ;;
    ADD LR15 LR15 {{ cr.input_group_rows }} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR14 CR0 ;;
    SET LR13 CR0 ; DEC LR2 1 ;;
plane:
    SET LR1 CR0 ; SET LR11 CR0 ; SET LR12 LR14 ;;
pixel:
    SET LR15 LR12 ; SET LR8 CR0 ;;
{% if in0_d2 // 128 %}
height_chunk:
    SET LR6 CR0 ; SET LR7 CR0 ;;
{% for i in range(4) %}
    {{ group('full_group_' ~ i, 32, cr.counts ~ '.L') }}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.counts }}.H height_chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
{% for i in range((in0_d2 % 128) // 32) %}
    {{ group('tail_group_' ~ i, 32, cr.counts ~ '.L') }}
{% endfor %}
{% if in0_d2 % 32 %}
    {{ group('tail_partial', in0_d2 % 32, cr.counts ~ '.L') }}
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.height_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR1 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.lanes }} pixel_nowrap ;;
    SET LR11 CR0 ; INC LR12 1 ;;
pixel_nowrap:
    BLT.S LR1 {{ cr.width }} pixel ;;
    ADD LR14 LR14 {{ cr.input_plane_rows }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.plane_total }} plane ;;
    HALT ;;
