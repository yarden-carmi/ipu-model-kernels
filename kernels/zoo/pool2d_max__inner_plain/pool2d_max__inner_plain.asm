{% set tiles = (in0_d3 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro tap(index, first=false) %}
    MULT.RC.VE {{ index }} CR1 0 LR5 {{ full }} {{ q }} ; ACC.MAX{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro pool(tile) %}
    {{ tap('LR5', true) }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR7 ; INC LR1 1 ;;
    {{ tap('LR6') }} ;;
    {{ tap('LR7') }} ;;
    {{ tap('LR8') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.window }} {{ 'LR5' if tile == 0 else 'LR6' }}{% if tile + 1 < tiles %} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1{% else %} ; INC LR2 1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR1 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR1 ; INC LR1 {{ tiles }} ;;
    INC LR7 128 ; INC LR8 129 ; INC LR9 1 ;;
    DEC LR0 1 ; DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ;;
row:
{% for tile in range(tiles) %}
    {{ pool(tile) }}
{% endfor %}
    LD.MULT R0 LR5 {{ cr.window }} ; INC LR0 {{ tiles }} ; INC LR1 {{ tiles }} ;;
{% if tiles == 2 %}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.STRIDE 64 on off LR5 ; LD.MULT R0 LR6 {{ cr.window }} ;;
{% endif %}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.STRIDE 64 on off {{ 'LR5' if tiles == 1 else 'LR9' }} ; BGE.S LR2 {{ cr.last }} final ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; BLT.S LR2 {{ cr.last }} row ;;
final:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    HALT ;;
