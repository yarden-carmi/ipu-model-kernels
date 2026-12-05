{% macro first(ds) %}
    MULT.VE LR0 {{ cr.scale_top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1
{% endmacro %}
{% macro store(ds) %}
    MULT.VE LR0 {{ cr.scale_base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1
{% endmacro %}
{% macro row(ds, advance, limit, loop) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ first(ds) }} ; INC {{ advance }} 1 ;;
    {{ store(ds) }} ; BLT.S {{ advance }} {{ limit }} {{ loop }} ;;
{% endmacro %}
{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR4 LR0 CR1 ; BEQ {{ cr.last }} {{ cr.lanes }} dense_start ;;
group:
    SET LR3 CR1 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
chunk:
    {{ row(full, 'LR3', cr.chunks, 'chunk') }}
tail:
    {{ row(tail, 'LR2', cr.groups, 'group') }}
    HALT ;;
dense_start:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 {{ cr.rows }} ;;
    DEC LR3 1 ; BEQ LR3 CR0 final_row ;;
dense:
    {{ first(full) }} ; DEC LR3 1 ;;
    {# Multiply reads the current R0 while the next row is loaded. #}
    {{ store(full) }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BNE LR3 CR0 dense ;;
final_row:
    {{ first(full) }} ;;
    {{ store(full) }} ; HALT ;;
