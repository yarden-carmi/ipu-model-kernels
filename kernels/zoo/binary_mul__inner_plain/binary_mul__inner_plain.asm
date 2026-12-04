{% macro row(half) %}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.ds_pair }}.{{ half }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1
{% endmacro %}
{% macro next_row() %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1
{% endmacro %}
{% macro short_groups(label, full) %}
{{ label }}:
{% for i in range(full) %}
    {{ row('H') }} ; {{ next_row() }}{% if i == full - 1 %} ; BEQ LR2 {{ cr.penultimate }} tail{% endif %} ;;
{% endfor %}
    {{ row('L') }} ; {{ next_row() }} ; BLT.S LR2 {{ cr.last_row }} {{ label }} ;;
{% endmacro %}

    // R0 holds the current row; each load prefetches the next row.
    // Memory operands see the incremented offsets, branches the old offsets.
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR1 1 ; BEQ {{ cr.chunks }} CR1 narrow ;;
    BEQ {{ cr.last }} {{ cr.full_lanes }} dense ;;
    BEQ {{ cr.chunks }} {{ cr.three }} triple ;;
    BEQ {{ cr.chunks }} {{ cr.two }} double ;;

group:
    SET LR3 CR1 ;;
chunk:
    {{ row('H') }} ; {{ next_row() }} ; INC LR3 1 ; BLT.S LR3 {{ cr.full_chunks }} chunk ;;
    BEQ LR2 {{ cr.last_row }} tail ;;
    {{ row('L') }} ; {{ next_row() }} ; BLT.S LR2 {{ cr.last_row }} group ;;

    {{ short_groups('triple', 2) }}
    {{ short_groups('double', 1) }}

narrow:
    BEQ LR2 {{ cr.last_row }} tail ;;
narrow_loop:
    {{ row('L') }} ; {{ next_row() }} ; BLT.S LR2 {{ cr.penultimate }} narrow_loop ;;
tail:
    {{ row('L') }} ;;
    HALT ;;

dense:
    {{ row('H') }} ; {{ next_row() }} ; BLT.S LR2 {{ cr.penultimate }} dense ;;
    {{ row('H') }} ;;
    HALT ;;
