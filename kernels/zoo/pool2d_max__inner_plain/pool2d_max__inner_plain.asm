{% set tiles = (in0_d3 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro tap(index, first=false) %}
    MULT.RC.VE {{ index }} CR1 0 LR5 {{ full }} {{ q }} ; ACC.MAX{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% if tiles == 1 %}
{# Each input row is loaded once. Keep one completed window in scratch
   while reducing the next; load the older window in a MAX word. #}
{% set rows = out0_d0 * out0_d1 * out0_d2 %}
{% macro reduce(dest, prev=none, rotate=false) %}
    {{ tap('LR5', true) }} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR7 ; INC LR0 1 ;;
    {{ tap('LR6') }} ;;
    {{ tap('LR7') }}{% if prev is not none %} ; LD.MULT R0 {{ prev }} {{ cr.window }}{% endif %} ;;
    {{ tap('LR8') }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.window }} {{ dest }}{% if rotate %} ; INC.MODP2 LR10 LR6 1{% endif %} ;;
{% endmacro %}
{% macro emit() -%}
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.STRIDE 64 on off LR5 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1
{%- endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR1 ; SET LR7 CR0 ; SET LR8 CR1 ;;
    SET LR10 CR0 ; SET LR11 CR1 ; INC LR7 128 ;;
    INC LR8 128 ; DEC LR0 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ;;
    {{ reduce('LR10') }}
{% if rows > 1 %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ;;
{% if rows > 2 %}
row:
    {{ reduce('LR11', 'LR10', true) }}
    {{ emit() }} ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; INC.MODP2 LR11 LR6 1 ; BLT.S LR2 {{ cr.steady_limit }} row ;;
{% endif %}
    {{ reduce('LR11', 'LR10') }}
    {{ emit() }} ;;
{% endif %}
    LD.MULT R0 {{ 'LR11' if rows > 1 else 'LR10' }} {{ cr.window }} ;;
    {{ emit() }} ;;
{% else %}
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
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.STRIDE 64 on off {{ 'LR5' if tiles == 1 else 'LR9' }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; BLT.S LR2 {{ cr.last }} row ;;
{% endif %}
    HALT ;;
