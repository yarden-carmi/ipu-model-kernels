{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro mac(scalar, op='ADD', next=true) %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ full }} {{ iq }} ; ACC.{{ op }} {% if next %}; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1{% endif %}
{%- endmacro %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR0 CR0 ; DEC LR10 1 ; SET LR11 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ; DEC LR11 1 ; SET LR14 {{ cr.lanes }}.H ;;
    DEC LR14 2 ; SET LR13 {{ cr.lanes }}.L ;;
    DEC LR13 2 ;;
pixel:
    SET LR6 CR0 ; SET LR5 CR0 ; SET LR9 {{ cr.tiles }} ;;
    DEC LR6 1 ; DEC LR5 1 ;;
tile:
    SET LR7 LR2 ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR5 {{ cr.b }} ; INC LR5 1 ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.{{ 'ADD.FIRST' if loop.first else 'ADD' }} {% if not loop.last %}; LD.MULT R0 LR5 {{ cr.b }} ; INC LR5 1{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; INC LR6 1 ;;
{# Each chunk loads one input row, then broadcasts its lanes in order. #}
{% for chunk in range((k + 127) // 128) %}
    LD.MULT R0 LR7 {{ cr.in0 }} ; INC LR7 1 ; SET LR8 LR11 ;;
tap_{{ chunk }}:
    {{ mac('LR8') }} ; INC LR8 1 ; BLT.S LR8 {{ 'LR13' if loop.last else 'LR14' }} tap_{{ chunk }} ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.neg }} ; DEC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.MAX ;;
{% if n % 128 %}
    BEQ LR9 CR1 last_tile ;;
{% endif %}
    ACTIVATE.QUANTIZE generic {{ full }} {{ oq }} {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR9 1 ; BLT.S CR1 LR9 tile ;;
{% if n % 128 %}
    B next_pixel ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR10 ; INC LR10 1 ;;
next_pixel:
{% endif %}
    ADD LR2 LR2 {{ cr.tap_count }} ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.m }} pixel ;;
    HALT ;;
