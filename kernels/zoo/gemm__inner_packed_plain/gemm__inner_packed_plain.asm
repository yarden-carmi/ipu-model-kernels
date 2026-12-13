{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro chunk(label, count, limit) %}
{{ label }}_setup:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ; DEC LR3 1 ;;
{% if count > 1 %}
{{ label }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.tiles }} ; INC LR3 1 ; BLT.S LR3 {{ limit }} {{ label }} ;;
{% endif %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ; INC LR3 1{% if label == 'full_chunk' %} ; DEC LR7 1 ; BNE LR7 CR1 full_chunk_setup{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR10 {{ cr.s0_n }} ; DEC LR6 1 ;;
channel:
    SET LR8 CR0 ; SET LR9 {{ cr.tiles }} ;;
tile:
    SUB LR2 LR8 {{ cr.tiles }} ; SET LR4 LR6 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ; SET LR7 {{ cr.chunks }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD ;;
{% if s0_k >= 128 %}
    {{ chunk('full_chunk', 128, cr.full_limit) }}
{% endif %}
{% if s0_k % 128 %}
    {{ chunk('partial_chunk', s0_k % 128, cr.partial_limit) }}
{% endif %}
{% if s0_m % 128 and s0_m > 128 %}
    BEQ LR9 CR1 last_tile ;;
    {{ store(cr.full) }}
    INC LR8 1 ; INC LR5 1 ; DEC LR9 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }}
    INC LR5 1 ;;
{% else %}
    {{ store(cr.tail) }}
    INC LR8 1 ; INC LR5 1 ; DEC LR9 1 ; BNE LR9 CR1 tile ;;
{% endif %}
    SET LR6 LR4 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    HALT ;;
