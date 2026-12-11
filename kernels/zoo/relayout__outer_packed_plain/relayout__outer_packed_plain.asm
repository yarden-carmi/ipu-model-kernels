{% if in0_d1 % 128 == 0 and in0_d2 % 2 == 0 %}
{# Both layouts are identical; stream their rows. #}
{% macro copy(mask, branch='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {{ branch }} ;;
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
row_loop:
{% if in0_d1 <= 128 %}
    {{ copy(cr.tail, '; INC LR4 1 ; BLT.S LR4 ' ~ cr.plane_limit ~ ' row_loop') }}
{% else %}
{% if in0_d1 // 128 > 32 %}
    SET LR3 CR0 ;;
full_loop:
    {{ copy(cr.active, '; INC LR3 1 ; BLT.S LR3 ' ~ cr.full_last ~ ' full_loop') }}
{% else %}
{% for i in range(in0_d1 // 128) %}
{% if loop.last and in0_d1 % 128 == 0 %}
    {{ copy(cr.active, '; INC LR4 1 ; BLT.S LR4 ' ~ cr.plane_limit ~ ' row_loop') }}
{% else %}
    {{ copy(cr.active) }}
{% endif %}
{% endfor %}
{% endif %}
{% if in0_d1 % 128 %}
    {{ copy(cr.tail, '; INC LR4 1 ; BLT.S LR4 ' ~ cr.plane_limit ~ ' row_loop') }}
{% elif in0_d1 // 128 > 32 %}
    INC LR4 1 ; BLT.S LR4 {{ cr.plane_limit }} row_loop ;;
{% endif %}
{% endif %}
    HALT ;;
{% else %}
{# Gather consecutive source elements into each padded destination row. #}
{% macro chunk(label, count, mask) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{{ label }}:
    SET LR4 CR0 ; SET LR5 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    ADDB LRD4 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ADDBI LRD6 1 ; INC LR1 1 ; INC LR8 1 ;;
    BLT.S LR1 LR12 {{ label }}_nowrap ;;
    SET LR1 CR0 ; INC LR3 1 ;;
{{ label }}_nowrap:
    BLT.S LR8 {{ count }} {{ label }} ;;
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ; SET LR14 CR0 ; SET LR2 CR0 ;;
    INC LR14 2 ;;
batch:
    SET LR9 CR0 ; SET LR13 CR0 ;;
pixel:
{% if in0_d1 // 128 %}
    SET LR11 CR0 ;;
full:
    {{ chunk('gather_full', 'LR12', cr.active) }}
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.full_count }} full ;;
{% endif %}
{% if in0_d1 % 128 %}
    {{ chunk('gather_tail', cr.channels if in0_d1 < 128 else cr.tail_count, cr.tail) }}
{% endif %}
    INC LR9 1 ; INC LR13 1 ;;
    BLT.S LR13 LR14 pixel_continue ;;
    SET LR13 CR0 ;;
    B align_group ;;
pixel_continue:
    BLT.S LR9 {{ cr.width }} pixel ;;
{% if in0_d2 % 2 %}
    ADD LR1 LR1 {{ cr.channels }} ;;
skip_padding:
    BLT.S LR1 LR12 align_group ;;
    DEC LR1 128 ; INC LR3 1 ;;
    B skip_padding ;;
{% endif %}
align_group:
    BEQ LR1 CR0 aligned ;;
    SET LR1 CR0 ; INC LR3 1 ;;
aligned:
    BLT.S LR9 {{ cr.width }} pixel ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.batches }} batch ;;
    HALT ;;
{% endif %}
