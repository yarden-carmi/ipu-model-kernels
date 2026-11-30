{% if 128 % in0_d3 == 0 and k in [256, 384, 512] and out0_d2 % 128 == 0 %}
{# Gather one logical input row into K-contiguous scratch. Keep all of its
   chunks in the cyclic register while streaming one weight row per MAC. #}
{% set c = k // 128 %}
{% set slots = ['LR0', 'LR10', 'LR11', 'LR12'] %}
{% macro gather() %}
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.full }}.H ; INC LR6 1
{%- endmacro %}
{% macro dot(final) %}
{% for j in range(c) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{% if j == 0 %} ; INC LR6 1{% endif %}{% if not final or j < c - 1 %} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }}{% endif %}{% if j == c - 1 and not final %} ; BLT.S LR6 LR13 dot_loop{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 {{ cr.in0_d2 }} ; SET LR7 CR0 ; SET LR14 {{ cr.rows }} ;;
    SET LR15 CR0 ; DEC LR7 1 ; SET LR13 CR0 ;;
    INC LR15 128 ; INC LR13 127 ;;
packed_row:
    SET LR10 {{ cr.k }} ; SET LR9 CR0 ;;
packed_chunk:
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
packed_group:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 {{ cr.in0_d3 }} ;;
{% if in0_d3 > 1 %}
    DEC LR3 1 ;;
packed_scalar:
    {{ gather() }} ; ADD LR1 LR1 {{ cr.chunks }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR3 1 ; BNE LR3 CR1 packed_scalar ;;
{% endif %}
    {{ gather() }} ; ADD LR1 LR1 {{ cr.chunks }} ; DEC LR4 1 ;;
    INC LR2 1 ; BEQ LR4 CR0 packed_head ;;
    SUB LR1 LR1 LR5 ; BNE LR2 LR15 packed_group_end ;;
    INC LR1 1 ; SET LR2 CR0 ; B packed_group_end ;;
packed_head:
    SUB LR1 LR1 {{ cr.chunks }} ; SET LR4 {{ cr.in0_d2 }} ;;
    INC LR1 1 ; SET LR2 CR0 ;;
packed_group_end:
    BNE LR6 LR13 packed_group ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR9 ; DEC LR10 128 ;;
    INC LR9 1 ; BNE LR10 CR0 packed_chunk ;;
    SET LR9 CR0 ; SET LR10 LR15 ; ADD LR11 LR15 LR15 ;;
    ADD LR12 LR11 LR15 ;;
{% for j in range(c) %}
    LD.MULT.CYCLIC LR9 {{ cr.packed }} {{ slots[j] }}{% if j > 0 %} ; INC LR9 1{% endif %}{% if j == c - 1 %} ; SET LR8 CR0 ; DEC LR13 1{% endif %} ;;
{% endfor %}
    DEC LR8 1 ; SET LR9 {{ cr.tiles }} ;;
packed_tile:
    INC LR8 1 ; LD.MULT R1 LR8 {{ cr.w }} ; SET LR6 CR0 ;;
    MULT.VE LR15 {{ 'CR1' if bias else 'CR0' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ; DEC LR6 1 ;;
dot_loop:
    {{ dot(false) }}
    {# Drain the last output lane without reading beyond the weight tile. #}
    {{ dot(true) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 packed_tile ;;
    INC LR13 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 packed_row ;;
    HALT ;;
{% else %}
{# Replay the merged input cursor for each output tile. LR1 is its row,
   LR2 its lane, LR3 and LR4 count down d3 and d2 respectively. #}
{% macro load(slot) %}LD.MULT.CYCLIC LR6 {{ cr.w }} {{ slot }} ; INC LR6 1{% endmacro %}
{% macro mac(slot, scalar, first=false) %}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro init_bias(scalar) %}
    {{ load('LR0') }} ;;
    {{ mac('LR0', scalar, true) }} ;;
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR15 CR0 ; SET LR7 CR0 ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.in0_d3 }} ;;
    INC LR15 128 ; SET LR4 {{ cr.in0_d2 }} ; SET LR14 {{ cr.rows }} ;;
row:
    SET LR10 LR1 ; SET LR11 LR2 ; SET LR12 LR3 ;;
    SET LR6 CR0 ; SET LR9 {{ cr.tiles }} ; SET LR13 LR4 ;;
    DEC LR6 1 ;;
tile:
    SET LR1 LR10 ; SET LR2 LR11 ; SET LR3 LR12 ;;
    SET LR8 {{ cr.k }} ; SET LR4 LR13 ;;
{{ init_bias('CR1' if bias else 'CR0') }}
scalar:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
scalar_ready:
{# Overlap the weight MAC with the next activation load. At a d3
   boundary, adjust the merged cursor before issuing another input load. #}
    {{ load('LR0') }} ; DEC LR3 1 ; DEC LR8 1 ; BEQ LR3 CR1 end_group ;;
    {{ mac('LR0', 'LR2') }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.chunks }} ; BNE LR3 CR0 scalar_ready ;;
end_group:
    {{ mac('LR0', 'LR2') }} ; ADD LR1 LR1 {{ cr.chunks }} ;;
    SET LR3 {{ cr.in0_d3 }} ; DEC LR4 1 ;;
    INC LR2 1 ; BEQ LR4 CR0 next_head ;;
    SUB LR1 LR1 LR5 ;;
    BNE LR2 LR15 next_scalar ;;
    INC LR1 1 ; SET LR2 CR0 ; B next_scalar ;;
next_head:
    SUB LR1 LR1 {{ cr.chunks }} ; SET LR4 {{ cr.in0_d2 }} ;;
    INC LR1 1 ; SET LR2 CR0 ;;
next_scalar:
    BNE LR8 CR0 scalar ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 last_tile ;;
{{ store(cr.full) }}
    B tile ;;
last_tile:
{{ store(cr.tail) }}
    DEC LR14 1 ;;
    BNE LR14 CR0 row ;;
    HALT ;;
{% endif %}
