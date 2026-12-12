{# The merge is a flat logical view: consume live lanes in physical row
   order, dropping the padding after each in0_d3 elements. #}
{% set aligned = s0_k % in0_d3 == 0 %}
{% set fast = aligned and in0_d3 in [32, 64, 128] %}
{% macro weight() -%}
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac(extra='') -%}
MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ weight() }} ; INC LR3 1{{ extra }} ;;
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endmacro %}
{% macro full_input_row(branch) %}
{% set group = in0_d3 // 32 %}
{% for i in range(32) %}
{% for j in range(group) %}
{% set lane = i * group + j %}
    {{ mac(' ; SUB LR7 LR7 ' ~ cr.in0_d3 if lane == in0_d3 - 3 else ' ; INC LR2 1' if lane == in0_d3 - 2 else branch if lane == in0_d3 - 1 else '') }}
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR11 {{ cr.minusone }} ; DEC LR5 1 ;;
{% if fast %}
    SET LR13 CR0 ;;
    INC LR13 127 ;;
{% endif %}
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }}{% if fast %} ; LD.MULT R1 LR8 {{ cr.in0 }}{% endif %} ;;
    {{ weight() }} ;;
tile:
    LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ; SET LR2 LR8 ; SET LR3 {{ 'LR13' if fast else 'LR11' }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; SET LR7 {{ cr.s0_k }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ weight() }} ;;
{% if fast %}
    {# R1 retains the first activation row across all output tiles. #}
    {{ full_input_row(' ; BEQ LR7 CR0 finish') }}
{% endif %}
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }}{% if aligned %} ; SET LR3 {{ cr.minusone }}{% endif %} ;;
{% if fast %}
    {{ full_input_row(' ; BNE LR7 CR0 chunk') }}
{% elif aligned %}
lane:
    {{ mac(' ; BNE LR3 ' ~ cr.last_lane ~ ' lane') }}
    INC LR2 1 ; SUB LR7 LR7 {{ cr.in0_d3 }} ;;
    BNE LR7 CR0 chunk ;;
{% else %}
lane:
    {{ mac(' ; DEC LR7 1 ; BEQ LR3 ' ~ cr.last_lane ~ ' advance') }}
    BNE LR7 CR0 lane ;;
    B finish ;;
advance:
    INC LR2 1 ; SET LR3 {{ cr.minusone }} ; BNE LR7 CR0 chunk ;;
{% endif %}
finish:
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    SET LR8 LR2 ; {% if not aligned %}SET LR11 LR3 ; {% endif %}DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
