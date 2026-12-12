{# Walk the logical merge view, skipping the unused lanes of each stored row. #}
{% set aligned = s0_k % in0_d3 == 0 and in0_d3 % 2 == 0 %}
{% macro weight() -%}
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac() -%}
MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ weight() }} ; INC LR3 1
{%- endmacro %}
{% macro store(ds) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ; INC LR10 1 ;;
    DEC LR4 1 ;;
    {{ weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ weight() }} ; SET LR2 LR8 ; SET LR7 {{ cr.s0_k }} ;;
{% if not aligned %}
    SET LR3 LR9 ;;
{% endif %}
chunk:
{% if aligned %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR11 ; SUB LR7 LR7 {{ cr.in0_d3 }} ;;
{% for i in range(in0_d3 // 4) %}
{% for j in range(4) %}
    {{ mac() }}{% if loop.first and i == 0 %} ; INC LR2 1{% endif %}{% if loop.last and i == in0_d3 // 4 - 1 and in0_d3 % 4 == 0 %} ; BNE LR7 CR0 chunk{% endif %} ;;
{% endfor %}
{% endfor %}
{% if in0_d3 % 4 %}
    {{ mac() }}{% if in0_d3 == 2 %} ; INC LR2 1{% endif %} ;;
    {{ mac() }} ; BNE LR7 CR0 chunk ;;
{% endif %}
{% else %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR3 1 ;;
lane:
    {{ mac() }} ; DEC LR7 1 ;;
    BEQ LR3 {{ cr.last_lane }} next_chunk ;;
    BNE LR7 CR0 lane ;;
    INC LR3 1 ; B finish ;;
next_chunk:
    INC LR2 1 ; SET LR3 CR0 ; BNE LR7 CR0 chunk ;;
{% endif %}
finish:
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; BEQ LR6 CR1 last_tile ;;
    {{ store(cr.full) }} ; DEC LR6 1 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ; SET LR8 LR2 {% if not aligned %}; SET LR9 LR3{% endif %} ;;
    INC LR5 1 ; BLT.S LR10 {{ cr.rows }} row ;;
    HALT ;;
