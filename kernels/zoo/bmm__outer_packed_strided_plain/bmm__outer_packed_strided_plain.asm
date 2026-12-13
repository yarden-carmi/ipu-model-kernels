{# Each output row holds queries for one RHS token. Keep that RHS in the
   cyclic register while streaming all query rows. The heads view is flat
   head-major, so the query pointer advances linearly through its packs. #}
{% set vec = in0_d0 == 1 and k >= 16 and (128 % k == 0 or k % 128 == 0) %}
{% set stream = vec and k <= 128 %}
{% set bgroup = (4 * in1_d3 + 127)//128 %}
{% set achunk = (in0_d0 + 127)//128 %}
{% macro dot(first, scalar=false) -%}
{% set half = 'H' if scalar else 'L' %}
{% if scalar %}MULT.RC.VE LR10 LR14 0 LR0{% else %}MULT.RC.VV LR10 R0 0 LR0{% endif %} {{ cr.dotds }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR9 {{ cr.dotds }}.{{ half }}
{%- endmacro %}
{% macro store(half) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
{%- endmacro %}
{% macro tile(slot,tail) %}
{% set tag = 'tail' if tail else 'full' %}
{% set width = (m-1)%128+1 if tail else 128 %}
    SUB LR9 LR0 CR1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% if width > 1 %}
{{ tag }}_dot_{{ slot }}:
    {{ dot(true) }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; ADD LR5 LR5 {{ cr.astep }} ; INC LR9 1 ; BLT.S LR9 {{ 'LR15' if tail else 'LR13' }} {{ tag }}_dot_{{ slot }} ;;
{% endif %}
    {{ dot(true) }} ; {{ store('H' if tail else 'L') }} ; INC LR9 1 ; INC LR1 1 ; ADD LR5 LR5 {{ cr.astep }} ;;
{% endmacro %}
{% macro head(slot) %}
{% set word = (slot*in1_d3)//128 %}
{% set lane = (slot*in1_d3)%128 %}
head_{{ slot }}:
    SET LR7 LR3 ; SET LR8 {{ cr.n }} ; SET LR10 {{ 'CR0' if vec else 'LR11' }} ;;
{% if word or (vec and lane) %}
    {% if word %}INC LR7 {{ word }} ;{% endif %}{% if vec and lane %} INC LR10 {{ lane }} ;{% endif %} ;;
{% endif %}
token_{{ slot }}:
    SET LR5 LR2 ; SET LR6 CR0 ; {% if stream %}LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0{% endif %} ;;
{% if stream %}
{% if m > 128 %}
    INC LR6 {{ (m-1)//128 }} ;;
full_{{ slot }}:
    {{ tile(slot,false) }}
    DEC LR6 1 ; BNE LR6 CR1 full_{{ slot }} ;;
{% endif %}
    {{ tile(slot,true) }}
{% else %}
    SET LR6 {{ cr.m }} ;;
tile_{{ slot }}:
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
query_{{ slot }}:
    SET LR12 LR5 ; SET LR15 LR7 ; SET LR13 CR0 ;;
    INC LR13 {{ (k+127)//128 if vec else k }} ; SET LR14 CR0 ; INC LR9 1 ;;
    {% if not vec and lane %} INC LR14 {{ lane }} ;; {% endif %}
    {% if vec %}
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR15 {{ cr.in1 }} LR0 ;;
    {{ dot(true) }} ; INC LR12 1 ; INC LR15 1 ; DEC LR13 1 ;;
chunks_{{ slot }}:
    LD.MULT R0 LR12 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR15 {{ cr.in1 }} LR0 ;;
    {{ dot(false) }} ; INC LR12 1 ; INC LR15 1 ; DEC LR13 1 ; BNE LR13 CR1 chunks_{{ slot }} ;;
    {% else %}
    LD.MULT R0 LR15 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    {{ dot(true,true) }} ; DEC LR13 1 ;;
scalar_next_{{ slot }}:
    BEQ LR13 CR0 dot_done_{{ slot }} ; INC.MODP2 LR14 CR1 7 ; INC LR12 {{ achunk }} ;;
    BNE LR14 CR0 scalar_a_{{ slot }} ;;
    LD.MULT R0 LR15 {{ cr.in1 }} ; INC LR15 1 ;;
scalar_a_{{ slot }}:
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    {{ dot(false,true) }} ; DEC LR13 1 ; B scalar_next_{{ slot }} ;;
dot_done_{{ slot }}:
    {% endif %}
    ADD LR5 LR5 {{ cr.astep }} ; DEC LR6 1 ; SET LR13 CR0 ;;
    INC LR13 127 ; BEQ LR6 CR0 store_tail_{{ slot }} ;;
    BLT.S LR9 LR13 query_{{ slot }} ;;
    {{ store('L') }} ; INC LR1 1 ; B tile_{{ slot }} ;;
store_tail_{{ slot }}:
    {{ store('H') }} ; INC LR1 1 ;;
{% endif %}
    ADD LR7 LR7 {{ cr.bstep }} ; DEC LR8 1 ; BNE LR8 CR1 token_{{ slot }} ;;
    SET LR2 LR5 ; DEC LR4 1 ;;
    BEQ LR4 CR0 next_outer ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    DEC LR1 1 ; INC LR13 125 ; INC LR15 {{ [(m-1)%128-2, 0] | max }} ;;
{% if stream and (m-1)%128 == 1 %} DEC LR15 1 ;; {% endif %}
outer:
    SET LR2 CR0 ; SET LR4 {{ cr.in1_d1 }} ;;
{% for slot in range(4) %}
    {{ head(slot) }}
{% endfor %}
    INC LR3 {{ bgroup }} ; B head_0 ;;
next_outer:
    INC LR11 1 ; SET LR12 CR0 ;;
    INC LR12 {{ out0_d0 }} ;;
    BEQ LR11 LR12 finish ;;
    DEC LR3 {{ ((in1_d1-1)//4)*bgroup }} ;;
    ADD LR3 LR3 {{ cr.bouter }} ; B outer ;;
finish:
    HALT ;;
