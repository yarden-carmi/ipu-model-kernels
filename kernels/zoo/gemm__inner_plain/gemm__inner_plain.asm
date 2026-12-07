{% set act = act_out0 | default('identity') %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% set qf = cr.qf_in0 ~ '.L' %}
{% set blocks = (k + 127) // 128 %}
{% set last = (k - 1) % 128 + 1 %}
{% macro weight() %}LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; INC LR3 1{% endmacro %}
{% macro scalar() %}MULT.RC.VE LR0 LR4 0 LR0 {{ full }} {{ qf }} ; ACC.ADD{% endmacro %}
{% macro bias() %}MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qf }} ; ACC.ADD.FIRST{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2{% endmacro %}
{% macro panel(label, size, limit, more=false) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; SET LR4 LR9 ;;
{% if size > 1 %}
{{ label }}:
    {{ scalar() }} ; {{ weight() }} ; INC LR4 1 ; BLT.S LR4 {{ limit }} {{ label }} ;;
{% endif %}
{% if more %}
    {{ scalar() }} ; {{ weight() }} ; INC LR4 1 ; DEC LR8 1 ; BNE LR8 LR13 panel ;;
{% else %}
    {{ scalar() }} ; INC LR4 1 ;;
{% endif %}
{% endmacro %}
    DEC LR9 1 ; DEC LR7 1 ; INC LR13 2 ;;
tile:
    SET LR1 LR9 ; SET LR2 LR5 ; SET LR6 LR11 ;;
    SET LR3 LR7 ;;
row:
    {{ weight() }} ; SET LR8 {{ cr.blocks }} ;;
    {{ bias() }} ; {{ weight() }} ;;
{% if blocks > 1 %}
panel:
    {{ panel('reduction', 128, cr.last_scalar, true) }}
{% endif %}
    {{ panel('reduction_tail', last, cr.last_short) }}
{% if n > 128 and n % 128 != 0 %}
    BEQ LR5 LR10 store_tail ;;
    {{ store(full) }} ; DEC LR6 1 ; SET LR12 LR3 ; B advance ;;
store_tail:
{% endif %}
    {{ store(tail) }} ; DEC LR6 1 ; SET LR12 LR3 ;;
advance:
    ADD LR2 LR2 {{ cr.tiles }} ; SET LR3 LR7 ; BNE LR6 CR0 row ;;
    SET LR7 LR12 ; INC LR5 1 ; BLT.S LR5 LR10 tile ;;
    HALT ;;
