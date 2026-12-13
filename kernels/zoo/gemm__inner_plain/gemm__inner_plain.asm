{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% set chunks = (k + 127) // 128 %}
{% set resident = chunks <= 3 %}
{% set slots = ['LR0', 'LR3', 'LR15'] %}
{% macro dot(slot) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR1 {{ f }}
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ qo }} {{ cr.out0 }} LR10 ; INC LR10 1
{%- endmacro %}
{# The output view splits the flattened projection into groups of out0_d3.
   LR4 walks the projection groups within an input token; LR9 advances only
   when that phase wraps. Save both cursors at each output plane boundary. #}
    SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR13 {{ cr.planes }} ;;
    DEC LR10 1 ;;
{% if resident and chunks > 1 %}
    SET LR3 CR0 ;;
    INC LR3 128 ;;
    ADD LR15 LR3 LR3 ;;
{% endif %}
plane:
    SET LR12 {{ cr.out0_d3 }} ;;
channel:
    SET LR4 LR7 ; SET LR9 LR8 ; SET LR11 LR5 ;;
tile:
    SET LR1 CR0 ; SET LR2 {{ cr.tail_last }} ; LD.MULT R0 LR9 {{ cr.in0 }} ; BEQ LR11 CR1 clear ;;
    SET LR2 CR0 ;;
    INC LR2 127 ;;
clear:
    MULT.VE LR0 CR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
{% if resident %}
{# Keep all K chunks resident across consecutive projection groups of a token. #}
load_token:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0{% if chunks > 1 %} ; SET LR14 LR9{% endif %} ;;
{% for i in range(1, chunks) %}
    INC LR14 1 ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} {{ slots[i] }} ;;
{% endfor %}
lane:
    ADD LR14 LR6 LR4{% if bias %} ; LD.MULT R0 LR14 {{ cr.w }}{% endif %} ;;
{% if bias %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR1 {{ f }} ; INC LR14 1 ; LD.MULT R0 LR14 {{ cr.w }} ;;
{% else %}
    INC LR14 1 ; LD.MULT R0 LR14 {{ cr.w }} ;;
{% endif %}
{% for i in range(chunks) %}
    {{ dot(slots[i]) }}{% if i + 1 < chunks %} ; INC LR14 1 ; LD.MULT R0 LR14 {{ cr.w }}{% else %} ; ADD LR4 LR4 {{ cr.wstep }}{% endif %} ;;
{% endfor %}
    BEQ LR4 {{ cr.wspan }} wrap ;;
    INC LR1 1 ; BLT.S LR1 LR2 lane ;;
    B store_tile ;;
wrap:
    SET LR4 CR0 ; ADD LR9 LR9 {{ cr.pitch }} ; INC LR1 1 ; BLT.S LR1 LR2 load_token ;;
{% else %}
lane:
    ADD LR14 LR6 LR4 ; SET LR15 LR9 ; SET LR3 {{ cr.chunks }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
{% if bias %}
    LD.MULT R0 LR14 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR1 {{ f }} ;;
{% endif %}
    INC LR14 1 ; LD.MULT R0 LR14 {{ cr.w }} ;;
    DEC LR3 1 ;;
chunk:
    {{ dot('LR0') }} ; INC LR15 1 ; LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR0 ;;
    INC LR14 1 ; LD.MULT R0 LR14 {{ cr.w }} ; DEC LR3 1 ; BNE LR3 CR1 chunk ;;
    {{ dot('LR0') }} ; ADD LR4 LR4 {{ cr.wstep }} ;;
    BNE LR4 {{ cr.wspan }} next_lane ;;
    SET LR4 CR0 ; ADD LR9 LR9 {{ cr.pitch }} ;;
next_lane:
    INC LR1 1 ; BLT.S LR1 LR2 lane ;;
{% endif %}
store_tile:
    BEQ LR11 CR1 last_tile ;;
    {{ store(f) }} ; DEC LR11 1 ; B tile ;;
last_tile:
    {{ store(cr.tail ~ '.L') }} ; ADD LR6 LR6 {{ cr.wspan }} ; DEC LR12 1 ; BNE LR12 CR1 channel ;;
    SET LR7 LR4 ; SET LR8 LR9 ; SET LR6 CR0 ;;
    DEC LR13 1 ; BNE LR13 CR1 plane ;;
    HALT ;;
