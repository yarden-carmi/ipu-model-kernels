{% set has_tail = (in0_d2 * in0_d3) % 128 != 0 %}
{% set full_rows = (in0_d2 * in0_d3) // 128 %}
{% set act = act_out0 | default('identity') %}
{% macro product(ds) %}MULT.RC.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1{% endmacro %}
{% macro advance() %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; INC LR1 1{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    DEC LR1 1 {% if has_tail and full_rows %}; SET LR3 {{ cr.pitch }}{% endif %} ;;
{% if has_tail %}
{% if full_rows %}
    DEC LR3 2 ;;
full_loop:
    {{ product(cr.full) }} ; {{ store(cr.full) }} ; {{ advance() }} ; BLT.S LR2 LR3 full_loop ;;
{% endif %}
plane_tail:
    BEQ LR2 {{ cr.last }} final_row ;;
    {{ product(cr.tail) }} ; {{ store(cr.tail) }} ; {{ advance() }} {% if full_rows %}; ADD LR3 LR3 {{ cr.pitch }}{% endif %} ; BGE.S LR0 CR0 {{ 'full_loop' if full_rows else 'plane_tail' }} ;;
{% else %}
    BEQ LR0 {{ cr.last }} final_row ;;
stream:
    {{ product(cr.full) }} ; {{ store(cr.full) }} ; {{ advance() }} ; BLT.S LR2 {{ cr.penultimate }} stream ;;
{% endif %}
final_row:
    {{ product(cr.tail) }} ; {{ store(cr.tail) }} ; INC LR1 1 ; HALT ;;
