{# Dot products accumulate directly into the output's row lanes. #}
{% macro load_weight() %}LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ; INC LR2 1{% endmacro %}
{% macro load_input() %}LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% endmacro %}
{% macro digit(first, prefetch='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if first %}.FIRST{% endif %} LR11 {{ cr.full }}.L{{ prefetch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR13 CR0 ; DEC LR9 1 ;;
channel:
    SET LR10 CR0 ; SET LR12 CR0 ;;
tile:
    SET LR11 CR0 ;;
row:
    SET LR2 LR8 ; SET LR3 LR12 ;;
    DEC LR2 1 ; DEC LR3 1 ;;
{% if bias %}
    INC LR2 {{ 3 * ((k + 127) // 128) }} ; LD.MULT.CYCLIC LR2 {{ cr.coeff }} LR0 ; INC LR2 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.full }}.L ;;
    SUB LR2 LR2 {{ 3 * ((k + 127) // 128) + 1 }} ;;
{% endif %}
    {{ load_input() }} ;;
    {{ load_weight() }} ;;
{% for chunk in range((k + 127) // 128) %}
    {{ digit(loop.first and not bias, ' ; ' ~ load_weight()) }}
    {{ digit(false, ' ; ' ~ load_weight()) }}
    {# The final digit consumes R0 before the next input replaces it. #}
    {{ digit(false, ' ; ' ~ load_input() if not loop.last else '') }}
{% if not loop.last %}
    {{ load_weight() }} ;;
{% endif %}
{% endfor %}
    ADD LR12 LR12 {{ cr.chunks }} ; INC LR11 1 ; BLT.S LR11 {{ cr.tile_count }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.row_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
    INC LR10 1 ; BLT.S LR10 LR14 tile ;;
    ADD LR8 LR8 LR15 ; SET LR12 CR0 ; INC LR10 1 ;;
    INC LR13 1 ; BLT.S LR13 {{ cr.blocks }} channel ;;
    HALT ;;
