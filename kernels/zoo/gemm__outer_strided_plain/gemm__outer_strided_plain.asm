{# Replay the merged input cursor for each output tile. LR1 is its row,
   LR2 its lane, LR3 and LR4 count down d3 and d2 respectively. #}
{% macro load(slot) %}LD.MULT.CYCLIC LR6 {{ cr.w }} {{ slot }} ; INC LR6 1{% endmacro %}
{% macro mac(slot, scalar, first=false) %}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro dot(scalar, first=false) %}
    {{ load('LR0') }}{% if not first %} ; DEC LR3 1 ; DEC LR8 1{% endif %} ;;
    {{ mac('LR0', scalar, first) }} ; {{ load('LR15') }}{% if not first %} ; ADD LR1 LR1 {{ cr.chunks }} ; BEQ LR3 CR0 wide_end_group{% endif %} ;;
    {{ mac('LR15', scalar) }}{% if not first %} ; LD.MULT R0 LR1 {{ cr.in0 }} ; B wide_scalar_ready{% endif %} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ;;
{% endmacro %}
{% set tag = 'wide' %}
    SET LR0 CR0 ; SET LR15 CR0 ; SET LR7 CR0 ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.in0_d3 }} ;;
    INC LR15 128 ; SET LR4 {{ cr.in0_d2 }} ; SET LR14 {{ cr.rows }} ;;
{{ tag }}_row:
    SET LR10 LR1 ; SET LR11 LR2 ; SET LR12 LR3 ;;
    SET LR6 CR0 ; SET LR9 {{ cr.tiles }} ; SET LR13 LR4 ;;
    DEC LR6 1 ;;
{{ tag }}_tile:
    SET LR1 LR10 ; SET LR2 LR11 ; SET LR3 LR12 ;;
    SET LR8 {{ cr.k }} ; SET LR4 LR13 ;;
{{ dot('CR1' if bias else 'CR0', true) }}
{{ tag }}_scalar:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{{ tag }}_scalar_ready:
{# Prefetch the next activation on the last weight plane, except at a
   d3 boundary where the merged input cursor must be adjusted first. #}
{{ dot('LR2') }}
{{ tag }}_end_group:
    {{ mac('LR15', 'LR2') }} ;;
    SET LR3 {{ cr.in0_d3 }} ; DEC LR4 1 ; INC LR2 1 ;;
    BEQ LR4 CR0 {{ tag }}_next_head ;;
    SUB LR1 LR1 {{ cr.head_stride }} ;;
    BNE LR2 LR15 {{ tag }}_next_scalar ;;
    INC LR1 1 ; SET LR2 CR0 ; B {{ tag }}_next_scalar ;;
{{ tag }}_next_head:
    SUB LR1 LR1 {{ cr.chunks }} ; SET LR4 {{ cr.in0_d2 }} ;;
    INC LR1 1 ; SET LR2 CR0 ;;
{{ tag }}_next_scalar:
    BNE LR8 CR0 {{ tag }}_scalar ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 {{ tag }}_last_tile ;;
{{ store(cr.full) }}
    B {{ tag }}_tile ;;
{{ tag }}_last_tile:
{{ store(cr.tail) }}
    DEC LR14 1 ;;
    BNE LR14 CR0 {{ tag }}_row ;;
    HALT ;;
