{# Seed one packed bias row, then gather K-lane dots directly into its M lanes. #}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro dot() %}
MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR11 {{ f }} ; INC LR11 1
{%- endmacro %}
{% macro store(ds) %}
ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1
{%- endmacro %}
{% macro channel(id) %}
    SET LR7 {{ cr.height }} ; SET LR8 LR1 ; B {{ id }}_segment ;;
{{ id }}_more:
    SET LR6 CR0 ;;
{{ id }}_segment:
    SET LR9 {{ cr.lanes }} ; SET LR12 LR4 ; SET LR15 LR8 ;;
    SUB LR9 LR9 LR6 ; DEC LR12 1 ;;
    BLT.S LR7 LR9 {{ id }}_short ;;
    B {{ id }}_seed ;;
{{ id }}_short:
    SET LR9 LR7 ;;
{{ id }}_seed:
    ADD LR10 LR6 LR9 ; SET LR13 {{ cr.chunks }} ; BNE LR6 CR0 {{ id }}_ready ;;
    ADD LR14 LR5 CR1 ; LD.MULT R0 LR14 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
{{ id }}_ready:
    DEC LR10 3 ; SUB LR7 LR7 LR9 ;;
{{ id }}_chunk:
    INC LR12 1 ; LD.MULT R0 LR12 {{ cr.w }} ; SET LR14 LR15 ; SET LR11 LR6 ;;
    DEC LR11 1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; INC LR15 1 ; BEQ LR9 CR1 {{ id }}_last ;;
{{ id }}_mac:
    {{ dot() }} ; ADD LR14 LR14 {{ cr.chunks }} ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; BNE LR11 LR10 {{ id }}_mac ;;
{{ id }}_last:
    {{ dot() }} ; DEC LR13 1 ; BNE LR13 CR1 {{ id }}_chunk ;;
    ADD LR6 LR11 CR1 ; ADD LR8 LR14 CR1 ;;
    BNE LR6 {{ cr.lanes }} {{ id }}_partial ;;
    {{ store(cr.full) }} ; SET LR6 CR0 ; BNE LR7 CR0 {{ id }}_more ;;
{{ id }}_partial:
    ADD LR4 LR12 CR1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR2 {{ cr.batches }} ; DEC LR5 1 ;;
batch:
    SET LR3 {{ cr.pairs }} ; SET LR4 CR0 ;;
pair:
    SET LR6 CR0 ;;
    {{ channel('even') }}
    {{ channel('odd') }}
{% if (2 * out0_d1) % 128 %}
    {{ store(cr.tail) }} ; DEC LR3 1 ; BNE LR3 CR1 pair ;;
{% else %}
    DEC LR3 1 ; BNE LR3 CR1 pair ;;
{% endif %}
    ADD LR1 LR1 {{ cr.batch_stride }} ; DEC LR2 1 ; BNE LR2 CR1 batch ;;
    HALT ;;
