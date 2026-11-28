{% set pack = 4 if n <= 32 and in0_d3 % 4 == 0 else (2 if n <= 64 and in0_d3 % 2 == 0 else 1) %}
{% macro mac(scalar, first=false, extra='') %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 {{ extra }} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR10 {{ cr.groups }} ; SET LR9 CR0 ;;
pixel:
    SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }} ;;
{% for p in range(1, pack) %}
    SET LR{{ 11 + p }} LR9 ;;
    INC LR{{ 11 + p }} {{ p }} ;;
{% endfor %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
tile:
    {{ mac('CR1', true, '; SET LR2 LR8 ; SET LR7 ' ~ cr.k) }}
{% for i in range(3) %}
    {{ mac('CR1') }}
{% endfor %}
channel:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% for p in range(pack) %}
    {% set scalar = 'LR9' if p == 0 else 'LR' ~ (11 + p) %}
    {% set last_pixel = loop.last %}
    {% for i in range(4) %}
    {{ mac(scalar, extra='; INC LR2 1 ; DEC LR7 1 ; BNE LR7 CR1 channel' if last_pixel and loop.last else '') }}
    {% endfor %}
{% endfor %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    INC LR9 {{ pack }} ;;
    BLT.S LR9 {{ cr.in0_d3 }} next_pixel ;;
    SET LR9 CR0 ; ADD LR8 LR8 {{ cr.in0_d1 }} ;;
next_pixel:
    DEC LR10 1 ; BNE LR10 CR1 pixel ;;
    DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
