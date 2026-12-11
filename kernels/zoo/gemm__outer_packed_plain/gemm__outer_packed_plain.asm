{# Keep the coarse/residual weight pipeline, reducing K lanes into spatial
   slots instead of broadcasting spatial lanes into output channels. #}
{% set chunks = (2 * k + 127) // 128 %}
{% set width = in0_d3 %}
{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% macro loadw() %}LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1{% endmacro %}
{% macro mac(first=false) %}MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; SET LR1 CR0{% endmacro %}
{% if chunks == 1 and width % 128 == 0 %}
{# The two pixels share one Ra load. Keep all four weight digits resident
   across the channel plane and pipeline the next pair on the last dot. #}
{% macro pair(next=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR1 {{ f }} ; INC LR1 1 ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR1 {{ f }} ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR1 {{ f }} ; INC LR1 1 ;;
    MULT.RC.VV LR9 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR1 {{ f }} ; INC LR6 1{% if next %} ; LD.MULT R0 LR6 {{ cr.in0 }} ; BLT.S LR1 LR12 pairs{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR7 128 ; INC LR8 128 ; INC LR9 192 ;;
    INC LR8 128 ; INC LR9 192 ;;
    SET LR12 CR0 ; DEC LR2 1 ;;
    INC LR12 125 ;;
batch:
    SET LR4 CR0 ; SET LR14 {{ cr.n }} ;;
channel:
    SET LR6 LR3 ; SET LR11 {{ cr.plane_rows }} ; SET LR13 LR4 ;;
    INC LR13 2 ; LD.MULT.CYCLIC LR13 {{ cr.w }} LR0 ;;
{% for slot in ['LR7', 'LR8', 'LR9'] %}
    INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.w }} {{ slot }} ;;
{% endfor %}
row:
    SET LR13 LR4 ; SET LR1 CR0 ; LD.MULT R1 LR4 {{ cr.w }} ;;
    MULT.VE LR7 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR13 1 ; LD.MULT R1 LR13 {{ cr.w }} ;;
    MULT.VE LR7 CR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; DEC LR1 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
pairs:
    {{ pair(true) }}
    {{ pair() }}
    {{ store(cr.full) }} ; DEC LR11 1 ;;
    BNE LR11 CR0 row ;;
    INC LR4 6 ; DEC LR14 1 ; BNE LR14 CR1 channel ;;
    SET LR3 LR6 ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
{% else %}
{% macro pixel(id, parity) %}
    BNE LR1 CR0 dot_{{ id }} ; SUB LR7 LR4 CR1 ;;
    {{ loadw() }} ;;
    {{ mac(true) }} ; {{ loadw() }} ;;
    {{ mac() }} ;;
dot_{{ id }}:
    SET LR7 LR4 ; SET LR13 LR6 ; SET LR8 CR0 ;;
    INC LR7 {{ 1 + parity * 2 * chunks }} ; INC LR8 {{ chunks }} ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
    {{ loadw() }} ;;
chunk_{{ id }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR1 {{ f }} ; {{ loadw() }} ; INC LR13 1 ;;
{% if chunks > 1 %}
    BEQ LR8 CR1 end_{{ id }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR1 {{ f }} ; DEC LR8 1 ; LD.MULT R0 LR13 {{ cr.in0 }} ;;
    {{ loadw() }} ; B chunk_{{ id }} ;;
end_{{ id }}:
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR1 {{ f }} ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.last_slot }} next_{{ id }} ;;
    {{ store(cr.full) }} ;;
next_{{ id }}:
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
batch:
    SET LR4 CR0 ; SET LR14 {{ cr.n }} ;;
channel:
    SET LR6 LR3 ; SET LR10 {{ cr.height }} ; SET LR1 CR0 ;;
group:
    SET LR11 CR0 ;;
    INC LR11 2 ;;
yloop:
{% if width >= 2 %}
    SET LR9 {{ cr.xpairs }} ;;
xloop:
    {{ pixel('even', 0) }}
    {{ pixel('odd', 1) }}
    INC LR6 {{ chunks }} ; DEC LR9 1 ; BNE LR9 CR1 xloop ;;
{% endif %}
{% if width % 2 %}
    {{ pixel('tail', 0) }}
    INC LR6 {{ chunks }} ;;
{% endif %}
    DEC LR10 1 ; DEC LR11 1 ; BEQ LR10 CR1 plane_end ;;
    BNE LR11 CR0 yloop ;;
{% if 2 * width % 128 %}
    {{ store(cr.tail) }} ; B group ;;
{% else %}
    B group ;;
{% endif %}
plane_end:
{% if in0_d2 % 2 and width % 128 %}
    {{ store(cr.odd_tail) }} ;;
{% elif not in0_d2 % 2 and 2 * width % 128 %}
    {{ store(cr.tail) }} ;;
{% endif %}
    ADD LR4 LR4 {{ cr.weight_stride }} ; DEC LR14 1 ; BNE LR14 CR1 channel ;;
    SET LR3 LR6 ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
{% endif %}
