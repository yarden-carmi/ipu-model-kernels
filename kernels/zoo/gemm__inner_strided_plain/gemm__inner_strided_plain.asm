{# Stream N-lane weights while broadcasting the merge-view input in place. #}
{% set aligned = s0_k % in0_d3 == 0 %}
{% macro load_weight() -%}
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac() -%}
MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR3 1
{%- endmacro %}
{% macro store(ds) -%}
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR11 1 ; DEC LR5 1 ;;
repeat_row:
    SET LR4 LR11 ; SET LR6 {{ cr.tiles }} ;;
    {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR7 {{ cr.s0_k }} ;;
{% if not aligned %}
    SET LR3 LR9 ;;
{% endif %}
chunk:
{% if aligned %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 LR11 ; SUB LR7 LR7 {{ cr.in0_d3 }} ;;
{% for group in range((in0_d3 + 15) // 16) %}
{% for j in range(16) if group * 16 + j < in0_d3 %}
    {{ mac() }}{% if group == 0 and j == 0 %} ; INC LR2 1{% endif %}{% if group * 16 + j == in0_d3 - 1 %} ; BNE LR7 CR0 chunk{% endif %} ;;
{% endfor %}
{% endfor %}
{% else %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR3 1 ;;
lane:
    {{ mac() }} ; DEC LR7 1 ;;
    BEQ LR3 {{ cr.last_lane }} next_chunk ;;
    BNE LR7 CR0 lane ;;
    INC LR3 1 ; B residual ;;
next_chunk:
    INC LR2 1 ; SET LR3 CR0 ; BNE LR7 CR0 chunk ;;
{% endif %}
residual:
    LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ; BEQ LR6 CR1 last_tile ;;
    {{ store(cr.full) }} ; DEC LR6 1 ; B tile ;;
last_tile:
    {{ store(cr.tail) }} ; SET LR8 LR2 {% if not aligned %}; SET LR9 LR3{% endif %} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.s0_m }} repeat_row ;;
    HALT ;;
