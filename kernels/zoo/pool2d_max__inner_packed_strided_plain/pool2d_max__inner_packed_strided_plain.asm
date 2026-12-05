{% set q = cr.qf_in0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set group_rows = 2 * ((in0_d2 + 8) // 9) %}
{% set partial = (in0_d2 % 9) * in0_d3 %}
{% macro rc(idx, first=false) %}
    MULT.RC.VE {{ idx }} CR1 0 LR0 {{ ds }} {{ q }} ; ACC.MAX{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro scalar(first=false) %}
    MULT.EE LR8 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if first %}.FIRST{% endif %} LR9 {{ cr.one }}.L
{%- endmacro %}
{% macro set_index(reg, value) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ value }} ;;
{% endmacro %}
{% macro right(ptr, last, tag) %}
    SET LR13 {{ ptr }} ; SET LR14 LR5 ; SET LR9 CR0 ;;
    INC LR14 {{ last }} ; INC LR9 {{ last }} ;;
    BGE.S LR1 {{ cr.last_even }} right_done_{{ tag }} ;;
    SET LR3 LR2 ; SET LR8 LR9 ;;
    INC LR3 1 ; DEC LR8 1 ; LD.MULT R0 {{ ptr }} {{ cr.in0 }} ;;
    LD.MULT R1 LR3 {{ cr.in0 }} ;;
    {{ scalar(true) }} ;;
    {{ scalar() }} ; INC LR8 1 ;;
    {{ scalar() }} ; SET LR8 LR5 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
right_done_{{ tag }}:
{% endmacro %}

{# Radius one over the packed stream. Bridge the four-lane hole between
   successive pairs explicitly. Logical image edges are fixed in the final
   pass, using only radius-one centers inside the corresponding image row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
    {{ set_index('LR5', 128) }}
    SET LR6 CR0 ; SET LR7 LR5 ; SET LR10 CR1 ;;
    DEC LR6 1 ; INC LR7 1 ;;
    {{ set_index('LR11', group_rows - 2) }}
    {{ set_index('LR12', group_rows) }}
    SET LR15 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
packed:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ;;
    {{ rc('LR6', true) }} ;;
    {{ rc('LR0') }} ;;
    {{ rc('LR10') }} ;;
    BEQ LR1 LR0 packed_left_done ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR9 LR0 ;;
    LD.MULT R1 LR13 {{ cr.in0 }} ; SET LR8 CR0 ;;
    {{ scalar(true) }} ;;
    {{ scalar() }} ; INC LR8 1 ;;
    {{ scalar() }} ; SET LR8 LR14 ;;
packed_left_done:
    {% if 0 < partial < 128 %}
    BEQ LR15 LR11 packed_short_even ;;
    {% endif %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.radius1 }} LR1 ; SET LR4 LR5 ;;
    DEC LR4 1 ;;
    {{ rc('LR4', true) }} ;;
    {{ rc('LR5') }} ;;
    {{ rc('LR7') }} ;;
    {% if partial > 128 %}BEQ LR15 LR11 packed_short_odd ;;{% endif %}
    {{ right('LR2', 9 * in0_d3 - 129, 'full') }}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.radius1 }} LR2 ;;
    {% if partial %}BEQ LR0 LR0 packed_next ;;{% endif %}
    {% if 0 < partial < 128 %}
packed_short_even:
    {{ right('LR1', partial - 1, 'short') }}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.radius1 }} LR1 ;;
    {% elif partial > 128 %}
packed_short_odd:
    {{ right('LR2', partial - 129, 'short') }}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.radius1 }} LR2 ;;
    {% endif %}
packed_next:
    INC LR15 2 ;;
    BLT.S LR15 LR12 packed_phase_ok ;;
    SET LR15 CR0 ;;
packed_phase_ok:
    INC LR2 2 ; INC LR1 2 ; BLT.S LR1 {{ cr.last_even }} packed ;;

{# Align pooled values, not raw input: every source and destination boundary
   is a multiple of four. Each reshape takes one quartet from the live Ra row. #}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 {{ cr.indices }} ;;
    {{ set_index('LR14', 128) }}
    SET LR10 LR14 ;;
    SET LR15 CR0 ; SET LR13 CR0 ;;
    INC LR13 {{ group_rows }} ;;
    {{ set_index('LR12', group_rows - 2 if partial < 128 else group_rows - 1) }}
    BEQ LR0 LR0 align_first ;;
align_tile:
    BGE.S LR3 {{ cr.plane }} vertical_init ;;
    SET LR6 CR0 ; SET LR7 {{ cr.indices }} ; SET LR8 LR0 ;;
align_span:
    SUB LR9 LR11 LR2 ; SUB LR14 LR10 LR8 ;;
    BLT.S LR9 LR14 align_span_ready ;;
    SET LR9 LR14 ;;
align_span_ready:
    ADD LR9 LR8 LR9 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.RESHAPE LRD4 LRD6 4 ; INC LR2 4 ; INC LR8 4 ;;
    BGE.S LR8 LR9 align_span_done ;;
    DEC LR9 4 ;;
align_four:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.RESHAPE LRD4 LRD6 4 ; ADDBI LRD4 4 ; ADDBI LRD6 4 ; INC LR8 4 ; BLT.S LR8 LR9 align_four ;;
    {# Source counters advance by the same distance as destination counters. #}
    SUB LR2 LR5 {{ cr.indices }} ;;
    INC.MODP2 LR2 CR0 7 ;;
    INC LR2 4 ;;
align_span_done:
    BLT.S LR2 LR11 align_same_source ;;
    SET LR2 CR0 ; SET LR5 {{ cr.indices }} ; INC LR1 1 ;;
    INC LR15 1 ;;
    {% if 0 < partial < 128 %}
    BGE.S LR12 LR15 align_wrap ;;
    INC LR1 1 ; INC LR15 1 ;;
align_wrap:
    {% endif %}
    BLT.S LR15 LR13 align_load ;;
    SET LR15 CR0 ;;
align_load:
    BGE.S LR1 {{ cr.packed_rows }} align_dest ;;
    {% if partial %}BEQ LR15 LR12 align_short ;;{% endif %}
    SET LR9 LR0 ; SET LR11 LR0 ; LD.MULT R0 LR1 {{ cr.radius1 }} ;;
    INC.MODP2 LR9 LR15 1 ;;
    BEQ LR9 LR0 align_full ;;
    INC LR11 {{ 9 * in0_d3 - 128 }} ; BEQ LR0 LR0 align_dest ;;
align_full:
    INC LR11 128 ; BEQ LR0 LR0 align_dest ;;
    {% if partial %}
align_short:
    SET LR11 LR0 ; LD.MULT R0 LR1 {{ cr.radius1 }} ;;
    INC LR11 {{ partial % 128 }} ; BEQ LR0 LR0 align_dest ;;
    {% endif %}
align_first:
    LD.MULT R0 LR1 {{ cr.radius1 }} ; SET LR11 LR0 ;;
    INC LR11 {{ partial if group_rows == 2 and 0 < partial < 128 else 128 }} ;;
    BEQ LR0 LR0 align_tile ;;
    BEQ LR0 LR0 align_dest ;;
align_same_source:
    ADDBI LRD4 4 ;;
align_dest:
    BGE.S LR8 LR10 align_store ;;
    ADDBI LRD6 4 ; BEQ LR0 LR0 align_span ;;
align_store:
    {{ set_index('LR14', 128) }}
    {% for tile in range(2) %}
    {% if tile == 0 %}BLT.S LR10 LR14 align_tail ;;{% endif %}
    ACTIVATE.QUANTIZE identity {{ ds if tile == 0 else cr.tail ~ '.L' }} {{ q }} {{ cr.aligned }} LR3 ; SET LR10 CR0 ;;
    INC LR3 1 ; INC LR10 {{ w - 128 if tile == 0 else 128 }} ; BLT.S LR3 {{ cr.plane }} align_tile ;;
    {% if tile == 0 %}BEQ LR0 LR0 vertical_init ;;
align_tail:
    {% endif %}
    {% endfor %}

vertical_init:
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    {{ set_index('LR4', 10) }}
    {{ set_index('LR10', 6) }}
    {{ set_index('LR13', 5) }}
    {{ set_index('LR11', 128) }}
    {{ set_index('LR6', w - 2) }}
output_row:
    {% for tile in range(2) %}
    SET LR5 LR3 ; SET LR7 LR10 ; SET LR12 {{ 'CR0' if tile == 0 else 'CR1' }} ;;
    {% if tile %}INC LR5 1 ; INC LR7 1 ;;{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.aligned }} LR0 ;;
    {{ rc('LR0', true) }} ; LD.MULT.CYCLIC LR5 {{ cr.aligned }} LR0 ; INC LR5 2 ;;
    {% for v in range(7) %}
    {{ rc('LR0') }} ; LD.MULT.CYCLIC LR5 {{ cr.aligned }} LR0 ; INC LR5 2 {% if not loop.last %}; BGE.S LR5 LR7 vertical_end_{{ tile }}{% endif %} ;;
    {% endfor %}
vertical_end_{{ tile }}:
    {{ rc('LR0') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.vertical }} LR12 ;;
    {% endfor %}
    LD.MULT.CYCLIC LR0 {{ cr.vertical }} LR0 ;;
    LD.MULT.CYCLIC LR12 {{ cr.vertical }} LR11 ;;
    LD.MULT R0 LR0 {{ cr.vertical }} ;;
    LD.MULT R1 LR12 {{ cr.vertical }} ;;
    {% for tile in range(2) %}
    SET LR8 {{ 'LR0' if tile == 0 else 'LR11' }} {% if tile != 0 %}; INC LR14 1{% endif %} ;;
    {{ rc('LR8', true) }} ; DEC LR8 3 ;;
    {{ rc('LR8') }} ; INC LR8 3 ;;
    {{ rc('LR8') }} ; INC LR8 3 ;;
    {% if tile != 0 %}{{ set_index('LR9', (w - 1) % 128) }}{% endif %}
    {% for distance in range(4) %}
      {% set x = distance if tile == 0 else w - 1 - distance %}
      {% set centers = [1, 3] if distance == 0 else ([1, 4] if distance == 1 else [1, 4, distance + 3]) %}
      {% for c in centers %}
        {{ scalar(loop.first) }} {% if loop.first %}; SET LR8 {{ 'CR1' if tile == 0 else 'LR6' }}{% if distance == 0 and tile == 0 %}; SET LR9 CR0{% elif distance > 0 %}; {{ 'INC' if tile == 0 else 'DEC' }} LR9 1{% endif %}{% else %}; {{ 'INC' if tile == 0 else 'DEC' }} LR8 {{ c - centers[loop.index0 - 1] }}{% endif %} ;;
      {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds if tile == 0 else cr.tail ~ '.L' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
    {% endfor %}
    INC LR1 1 ; INC LR14 1 ;;
    BLT.S LR1 LR13 no_start ;;
    INC LR3 2 ;;
no_start:
    BGE.S LR4 {{ cr.plane }} no_end ;;
    INC LR4 2 ; INC LR10 2 ;;
no_end:
    BLT.S LR14 {{ cr.plane }} output_row ;;
    HALT ;;
