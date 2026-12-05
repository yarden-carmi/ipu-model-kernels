{% set fast = 128 % in0_d3 == 0 and k in [256, 384, 512] and out0_d2 % 128 == 0 %}
{% macro store(half, ptr) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ ptr }}{% endmacro %}
{% if fast %}
{% set c = k // 128 %}
{% set slots = ['LR0', 'LR10', 'LR11', 'LR12'] %}
{% set tiled = in0_d3 % 8 == 0 %}
{% set groups = in0_d3 // 8 %}
{% set positions = k // in0_d3 %}
{% macro pattern(lo, hi, pair) %}
    SET {{ lo }} {{ cr.byte_lanes }} ; SET {{ hi }} {{ cr.byte_lanes }} ;;
    ADDBI {{ pair }} 4 ;;
    SET {{ lo }} {{ cr.byte_lanes }} ;;
{% endmacro %}
{% macro transpose_feature(j) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0{% if j %} ; ADDBI LRD12 1{% endif %} ; ADD LR6 LR6 {{ cr.chunks }}{% if j < 7 %} ; LD.MULT R0 LR6 {{ cr.in0 }}{% else %} ; ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.qf_in0 }}.L {{ cr.transposed }} LR8 ; INC LR8 1{% endif %} ;;
{% endmacro %}
{% macro collect(j) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD12 0{% if j %} ; ADDBI LRD12 8{% endif %} ; INC LR8 1{% if j < groups - 1 %} ; LD.MULT R0 LR8 {{ cr.transposed }}{% endif %} ;;
{% endmacro %}
{% macro gather() %}
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.width }}.H ; INC LR6 1
{%- endmacro %}
{% macro group_body(id) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 {{ cr.width }}.L ;;
{% if in0_d3 > 1 %}
    DEC LR3 1 ;;
scalar_{{ id }}:
    {{ gather() }} ; ADD LR1 LR1 {{ cr.chunks }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; DEC LR3 1 ; BNE LR3 CR1 scalar_{{ id }} ;;
{% endif %}
    {{ gather() }} ; ADD LR1 LR1 {{ cr.chunks }} ; DEC LR4 1 ;;
    INC LR2 1 ; BEQ LR4 CR0 head_{{ id }} ;;
    SUB LR1 LR1 LR5 ; BNE LR2 LR15 group_end_{{ id }} ;;
    INC LR1 1 ; SET LR2 CR0 ; B group_end_{{ id }} ;;
head_{{ id }}:
    SUB LR1 LR1 {{ cr.chunks }} ; SET LR4 {{ cr.in0_d2 }} ;;
    INC LR1 1 ; SET LR2 CR0 ;;
group_end_{{ id }}:
{% endmacro %}
{% macro dot(final) %}
{% for j in range(c) %}
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{% if j == 0 %} ; INC LR6 1{% endif %}{% if not final or j < c - 1 %} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }}{% endif %}{% if j == c - 1 and not final %} ; BLT.S LR6 LR13 dot_loop{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 {{ cr.in0_d2 }} ; SET LR7 CR0 ; SET LR14 {{ cr.rows }} ;;
    DEC LR7 1 ;;
{% if tiled %}
{# Tile one stored input block at a time. Rows that cross a block or head
   use the scalar gather; they never read padding in the transpose. #}
transpose_block:
    {{ pattern('LR10', 'LR11', 'LRD10') }}
    SET LR15 {{ cr.byte_lanes }} ; SET LR8 CR0 ; SET LR9 CR0 ;;
    ADD LR15 LR15 LR15 ; DEC LR8 1 ; INC LR9 16 ;;
    ADD LR15 LR15 LR15 ;;
    ADD LR15 LR15 LR15 ;;
transpose_positions:
{% if groups <= 8 %}
    SET LR6 LR1 ;;
{% for group in range(groups) %}
    SET LR12 LR15 ; SET LR13 LR15 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    ADDBI LRD12 32 ;;
    SET LR12 LR15 ;;
{% for j in range(8) %}{{ transpose_feature(j) }}{% endfor %}
{% endfor %}
{% else %}
    SET LR6 LR1 ; SET LR3 CR0 ;;
    INC LR3 {{ groups }} ;;
transpose_features:
    SET LR12 LR15 ; SET LR13 LR15 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    ADDBI LRD12 32 ;;
    SET LR12 LR15 ;;
{% for j in range(8) %}{{ transpose_feature(j) }}{% endfor %}
    DEC LR3 1 ; BNE LR3 CR1 transpose_features ;;
{% endif %}
    ADDBI LRD10 8 ; DEC LR9 1 ; BNE LR9 CR1 transpose_positions ;;
choose_row:
    SET LR8 CR0 ; SET LR15 CR0 ;;
    INC LR8 {{ 128 - positions }} ; INC LR15 {{ positions }} ;;
    BLT.S LR2 LR8 check_head ;;
    B scalar_row ;;
check_head:
    BLT.S LR15 LR4 tiled_row ;;
    B scalar_row ;;
tiled_row:
    SET LR9 LR2 ; SET LR8 CR0 ; SET LR15 CR0 ;;
    INC LR15 8 ;;
tile_index:
    BLT.S LR9 LR15 tile_index_done ;;
    DEC LR9 8 ; INC LR8 {{ groups }} ; B tile_index ;;
tile_index_done:
    ADD LR9 LR9 LR9 ;;
    ADD LR9 LR9 LR9 ;;
    ADD LR9 LR9 LR9 ; SET LR15 CR0 ; SET LR6 CR0 ;;
    INC LR15 56 ; DEC LR6 1 ;;
{% for id in range(c) %}
    {{ pattern('LR12', 'LR13', 'LRD12') }}
{% if 128 // in0_d3 <= 4 %}
{% for group in range(128 // in0_d3) %}
    LD.MULT R0 LR8 {{ cr.transposed }} ; SET LR10 {{ cr.byte_lanes }} ; SET LR11 {{ cr.byte_lanes }} ;;
    ADDBI LRD10 4 ;;
    SET LR10 {{ cr.byte_lanes }} ;;
    ADDB LRD10 LR9 ;;
{% for j in range(groups) %}{{ collect(j) }}{% endfor %}
    INC LR9 8 ; BEQ LR9 LR15 collect_unroll_wrap_{{ id }}_{{ group }} ;;
    DEC LR8 {{ groups }} ; B collect_unroll_next_{{ id }}_{{ group }} ;;
collect_unroll_wrap_{{ id }}_{{ group }}:
    SET LR9 CR0 ;;
collect_unroll_next_{{ id }}_{{ group }}:
    ADDBI LRD12 8 ;;
{% endfor %}
{% else %}
    SET LR3 CR0 ;;
    INC LR3 {{ 128 // in0_d3 }} ;;
collect_group_{{ id }}:
    LD.MULT R0 LR8 {{ cr.transposed }} ; SET LR10 {{ cr.byte_lanes }} ; SET LR11 {{ cr.byte_lanes }} ;;
    ADDBI LRD10 4 ;;
    SET LR10 {{ cr.byte_lanes }} ;;
    ADDB LRD10 LR9 ;;
{% for j in range(groups) %}{{ collect(j) }}{% endfor %}
    INC LR9 8 ; BEQ LR9 LR15 collect_wrap_{{ id }} ;;
    DEC LR8 {{ groups }} ; B collect_next_{{ id }} ;;
collect_wrap_{{ id }}:
    SET LR9 CR0 ;;
collect_next_{{ id }}:
    ADDBI LRD12 8 ; DEC LR3 1 ; BNE LR3 CR1 collect_group_{{ id }} ;;
{% endif %}
    INC LR6 1 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR6 ;;
{% endfor %}
    INC LR2 {{ positions }} ; DEC LR4 {{ positions }} ; SET LR3 CR0 ;;
    B packed_ready ;;
{% endif %}
scalar_row:
    SET LR15 CR0 ; SET LR10 CR0 ; SET LR9 CR0 ;;
    INC LR15 128 ;;
{% for step in range(c) %}
    INC LR10 128 ;;
{% endfor %}
packed_chunk:
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% if 128 // in0_d3 <= 32 %}
{% for id in range(128 // in0_d3) %}{{ group_body(id) }}{% endfor %}
{% else %}
    SET LR13 CR0 ;;
    INC LR13 127 ;;
scalar_group:
    {{ group_body('loop') }}
    BNE LR6 LR13 scalar_group ;;
{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR9 ; DEC LR10 128 ;;
    INC LR9 1 ; BNE LR10 CR0 packed_chunk ;;
    SET LR3 CR1 ;;
packed_ready:
    SET LR9 CR0 ; SET LR15 CR0 ; SET LR13 CR0 ;;
    INC LR15 128 ; INC LR13 126 ;;
    SET LR10 LR15 ; ADD LR11 LR15 LR15 ;;
    ADD LR12 LR11 LR15 ;;
{% for j in range(c) %}
    LD.MULT.CYCLIC LR9 {{ cr.packed }} {{ slots[j] }}{% if j > 0 %} ; INC LR9 1{% endif %} ;;
{% endfor %}
    SET LR8 CR0 ; SET LR9 {{ cr.tiles }} ;;
    DEC LR8 1 ;;
packed_tile:
    INC LR8 1 ; LD.MULT R1 LR8 {{ cr.w }} ; SET LR6 CR0 ;;
    MULT.VE LR15 {{ 'CR1' if bias else 'CR0' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ; DEC LR6 1 ;;
dot_loop:
    {{ dot(false) }}
    {{ dot(true) }}
    {{ store('L', 'LR7') }} ; INC LR7 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 packed_tile ;;
    DEC LR14 1 ; BEQ LR14 CR1 finished ;;
{% if tiled %}
    BNE LR3 CR0 transpose_block ;;
    B choose_row ;;
{% else %}
    B scalar_row ;;
{% endif %}
finished:
    HALT ;;
{% else %}
{% macro load(slot) %}LD.MULT.CYCLIC LR6 {{ cr.w }} {{ slot }} ; INC LR6 1{% endmacro %}
{% macro mac(slot, scalar, first=false) %}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR15 CR0 ; SET LR7 CR0 ;;
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.width }}.L ;;
    INC LR15 128 ; SET LR4 {{ cr.in0_d2 }} ; SET LR14 {{ cr.rows }} ;;
row:
    SET LR10 LR1 ; SET LR11 LR2 ; SET LR12 LR3 ;;
    SET LR6 CR0 ; SET LR9 {{ cr.tiles }} ; SET LR13 LR4 ;;
    DEC LR6 1 ;;
tile:
    SET LR1 LR10 ; SET LR2 LR11 ; SET LR3 LR12 ;;
    SET LR4 LR13 ;;
    {{ load('LR0') }} ;;
    {{ mac('LR0', 'CR1' if bias else 'CR0', true) }} ;;
scalar:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
scalar_ready:
    {{ load('LR0') }} ; DEC LR3 1 ; DEC LR8 1 ; BEQ LR3 CR1 end_group ;;
    {{ mac('LR0', 'LR2') }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.chunks }} ; BNE LR3 CR0 scalar_ready ;;
end_group:
    {{ mac('LR0', 'LR2') }} ; ADD LR1 LR1 {{ cr.chunks }} ;;
    SET LR3 {{ cr.width }}.L ; DEC LR4 1 ;;
    INC LR2 1 ; BEQ LR4 CR0 next_head ;;
    SUB LR1 LR1 LR5 ;;
    BNE LR2 LR15 next_scalar ;;
    INC LR1 1 ; SET LR2 CR0 ; B next_scalar ;;
next_head:
    SUB LR1 LR1 {{ cr.chunks }} ; SET LR4 {{ cr.in0_d2 }} ;;
    INC LR1 1 ; SET LR2 CR0 ;;
next_scalar:
    BNE LR8 CR0 scalar ;;
    SET LR8 CR0 ; DEC LR9 1 ;;
{% for step in range(14, -1, -1) %}
{% if k // (2 ** step) % 2 %}
    ADD LR8 LR8 LR8 ; INC LR8 1 ;;
{% elif k >= 2 ** step %}
    ADD LR8 LR8 LR8 ;;
{% endif %}
{% endfor %}
    BEQ LR9 CR0 last_tile ;;
    {{ store('L', 'LR7') }} ;;
    INC LR7 1 ; B tile ;;
last_tile:
    {{ store('H' if out0_d2 % 128 else 'L', 'LR7') }} ;;
    INC LR7 1 ; DEC LR14 1 ;;
    BNE LR14 CR0 row ;;
    HALT ;;
{% endif %}
