{# Each cyclic weight row contributes one K position to 128 output channels. #}
{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
{% macro mac(scalar, first=false) %}
MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro store(ds, last=false) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% if not last %}
    INC LR5 1 ; B tile ;;
{% endif %}
{% endmacro %}
{% macro lanes(label) %}
    SET LR3 {{ cr.minus_one }} ; {{ load() }} ;;
{% if in0_d3 > 1 %}
{{ label }}:
    {{ mac('LR3') }} ; INC LR3 1 ; {{ load() }} ; BLT.S LR3 {{ cr.lane_limit }} {{ label }} ;;
{% endif %}
{% endmacro %}
{% set rows = in0_d0 * in0_d1 * in0_d2 %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
tile:
    SET LR2 {{ cr.minus_one }} ; SET LR9 {{ cr.rows }} ; {{ load() }} ;;
    {{ mac('CR1', true) }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
{% if rows <= 32 %}
{% for row in range(rows) %}
    {{ lanes('lane_' ~ row) }}
    {{ mac('LR3') }} ; INC LR3 1{% if loop.last %} ; LD.MULT R0 LR5 {{ cr.in1 }}{% else %} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1{% endif %} ;;
{% endfor %}
{% else %}
chunk:
    DEC LR9 1 ;;
    {{ lanes('lane') }}
    {{ mac('LR3') }} ; INC LR3 1 ; BEQ LR9 CR0 residual ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; B chunk ;;
residual:
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR5 {{ cr.last_tile }} tail ;;
    {{ store(cr.full) }}
tail:
    {{ store(cr.tail, true) }}
    HALT ;;
