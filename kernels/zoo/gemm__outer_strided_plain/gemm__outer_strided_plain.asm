{% set fast = 128 % in0_d3 == 0 and k in [256, 384, 512] and out0_d2 % 128 == 0 %}
{% macro store(half, ptr) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ ptr }}{% endmacro %}
{% if fast %}
{% set c = k // 128 %}
{% set slots = ['LR0', 'LR10', 'LR11', 'LR12'] %}
{% set positions = k // in0_d3 %}
{# A packed row must not cross both a tile boundary and a head boundary. #}
{% set stride = in0_d3 == 64 and in0_d2 >= positions and (in0_d2 % 128 == 0 or in0_d2 % 128 >= positions) %}
{% macro stride_mac(h, v, dst) %}
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 16 {{ h }} {{ v }} {{ dst }}
{%- endmacro %}
{% macro scratch_store(ptr) %}ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.transposed }} {{ ptr }}{% endmacro %}
{% macro exchange(id, radix, src, dst, from_input=false) %}
    SET LR9 {{ 'LR5' if from_input else 'CR0' }} ; SET LR8 CR0 ; SET LR10 CR0 ;;
    INC LR10 {{ 64 // radix }}{% if src %} ; INC LR9 {{ src }}{% endif %}{% if dst %} ; INC LR8 {{ dst }}{% endif %} ;;
exchange_{{ id }}:
{% for s in range(radix) %}
    SET LR6 LR9 ; LD.MULT R0 LR6 {{ cr.in0 if from_input else cr.workspace }}{% if s %} ; INC LR8 {{ 64 // radix }}{% endif %} ;;
{% for f in range(radix) %}
    {{ stride_mac('on_inv' if s % 2 else 'on', ('on_inv' if s >= 2 else 'on') if radix == 4 else 'off', (['LR0','LR11','LR12','LR13'] if radix == 4 else ['LR0','LR12'])[f]) }}{% if f < radix - 1 %} ; {{ 'ADD LR6 LR6 ' ~ cr.chunks if from_input else 'INC LR6 1' }} ; LD.MULT R0 LR6 {{ cr.in0 if from_input else cr.workspace }}{% else %} ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.workspace }} LR8{% if s == radix - 1 %} ; DEC LR10 1{% endif %}{% endif %} ;;
{% endfor %}
{% endfor %}
    {% if from_input %}ADD LR9 LR6 {{ cr.chunks }}{% else %}ADD LR9 LR6 CR1{% endif %} ; DEC LR8 {{ 64 - 64 // radix - 1 }} ; BNE LR10 CR0 exchange_{{ id }} ;;
{% endmacro %}
{% macro unpack(odd, second) %}
    {{ stride_mac('on_inv' if odd else 'on', 'off', 'LR10' if second else 'LR0') }} ; INC LR1 1{% if second %} ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR6{% endif %}
{%- endmacro %}
{% macro fast_unpack(odd) %}
    SET LR6 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR1 {{ cr.transposed }} ;;
    DEC LR6 1 ; INC LR10 2 ;;
{% for j in range(positions) %}
    {{ unpack(odd, j % 2) }}{% if j < positions - 1 %} ; LD.MULT R0 LR1 {{ cr.transposed }}{% endif %}{% if j % 2 %} ; INC LR6 1{% endif %}{% if j == positions - 1 %} ; DEC LR2 {{ positions }} ; B packed_ready{% endif %} ;;
{% endfor %}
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
    MULT.RC.VV {{ slots[j] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{% if j == 0 %} ; INC LR6 1{% endif %}{% if not final or j < c - 1 %} ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }}{% elif final %} ; {{ store('L', 'LR7') }} ; INC LR7 1 ; DEC LR9 1 ; BNE LR9 CR1 packed_tile{% endif %}{% if j == c - 1 and not final %} ; BLT.S LR6 LR13 dot_loop{% endif %} ;;
{% endfor %}
{% endmacro %}
{% if stride %}
    {# Exchange position bits [0,4], [1,6], [2], [3] against
       feature bits in four stride passes. Bit 5 remains in lane bit 0. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR7 CR0 ; SET LR14 {{ cr.rows }} ;;
    INC LR1 64 ; DEC LR7 1 ; SET LR15 {{ cr.chunks }} ;;
stride_block:
    SET LR11 CR1 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 2 ; INC LR13 3 ;;
    {{ exchange('a', 4, 0, 0, true) }}
    {{ exchange('b', 4, 0, 64) }}
    {{ exchange('c', 2, 64, 0) }}
    SET LR8 CR0 ; SET LR6 CR0 ;;
    INC LR6 64 ;;
    DEC LR8 1 ; BGE.S LR1 LR6 stride_slot ;;
    INC LR8 64 ;;
stride_slot:
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR10 2 ;;
stride_high:
    SET LR11 LR12 ;;
stride_mid:
    SET LR6 LR9 ; LD.MULT R0 LR6 {{ cr.workspace }} ;;
{% for p in range(16) %}
{% set offset = (p % 2) * 2 + (p // 2 % 2) * 8 + (p // 4 % 2) * 32 %}
{% set next = p + 1 %}
{% set delta = (next % 2) * 2 + (next // 2 % 2) * 8 + (next // 4 % 2) * 32 - offset - 1 %}
    {{ stride_mac('on_inv' if p >= 8 else 'on', 'off', 'LR0') }} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.workspace }} ;;
    {{ stride_mac('on_inv' if p >= 8 else 'on', 'off', 'LR12') }} ; INC LR8 1 ; {{ scratch_store('LR8') }}{% if p < 15 %} ; {{ 'INC' if delta > 0 else 'DEC' }} LR6 {{ delta | abs }} ; LD.MULT R0 LR6 {{ cr.workspace }}{% endif %} ;;
{% endfor %}
    INC LR9 4 ; DEC LR11 1 ; BNE LR11 CR1 stride_mid ;;
    INC LR9 8 ; DEC LR10 1 ; BNE LR10 CR1 stride_high ;;
    INC LR5 1 ; DEC LR15 1 ; BNE LR15 CR1 stride_prefetched ;;
    SET LR15 {{ cr.chunks }} ; SET LR6 {{ cr.chunks }} ;;
{% for j in range(6) %}
    ADD LR6 LR6 LR6 ;;
{% endfor %}
    SUB LR6 LR6 {{ cr.chunks }} ;;
    ADD LR5 LR5 LR6 ;;
stride_prefetched:
    BNE LR2 CR0 stride_edge ;;
    SET LR1 CR0 ; SET LR3 CR0 ;;
    INC LR2 32 ; SET LR4 {{ cr.in0_d2 }} ;;
stride_row:
    SET LR8 CR0 ;;
    INC LR8 {{ positions }} ;;
    BGE.S LR8 LR4 stride_prefetch ;;
    BGE.S LR8 LR2 stride_segment ;;
    DEC LR4 {{ positions }} ; BLT.S LR3 CR0 stride_odd ;;
    {{ fast_unpack(false) }}
stride_odd:
    {{ fast_unpack(true) }}
stride_segment:
    SET LR8 CR0 ; BEQ LR14 CR1 stride_edge ;;
    DEC LR8 2 ;;
    BEQ LR3 LR8 stride_block ;;
    B stride_edge ;;
stride_prefetch:
    BNE LR14 CR1 stride_block ;;
stride_edge:
    SET LR6 CR0 ; SET LR10 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ c }} ;;
edge_position:
    LD.MULT R0 LR1 {{ cr.transposed }} ; BLT.S LR3 CR0 edge_odd ;;
    {{ stride_mac('on', 'off', 'LR10') }} ; INC LR1 1 ; DEC LR2 1 ; DEC LR4 1 ; B edge_next ;;
edge_odd:
    {{ stride_mac('on_inv', 'off', 'LR10') }} ; INC LR1 1 ; DEC LR2 1 ; DEC LR4 1 ;;
edge_next:
    BEQ LR4 CR0 edge_head ;;
    BNE LR2 CR0 edge_finish ;;
    INC LR2 32 ; BLT.S LR3 CR0 edge_from_odd ;;
    SUB LR3 LR0 LR3 ;;
    DEC LR1 32 ; DEC LR3 1 ; B edge_finish ;;
edge_from_odd:
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
    INC LR3 2 ; BEQ LR3 LR8 edge_finish ;;
    B edge_rotate ;;
edge_head:
    SET LR4 {{ cr.in0_d2 }} ; SET LR2 CR0 ;;
    INC LR2 32 ;;
edge_rotate:
    SET LR8 CR0 ;;
    INC LR8 64 ;;
    BGE.S LR8 LR1 edge_slot_one ;;
    SET LR1 CR0 ; B edge_phase ;;
edge_slot_one:
    SET LR1 LR8 ;;
edge_phase:
    SET LR3 CR0 ;;
edge_finish:
    BEQ LR10 CR0 edge_second ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.packed }} LR6 ; SET LR10 CR0 ; DEC LR9 1 ;;
    INC LR6 1 ; BNE LR9 CR0 edge_position ;;
    B packed_ready ;;
edge_second:
    INC LR10 2 ; B edge_position ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 {{ cr.in0_d2 }} ; SET LR7 CR0 ; SET LR14 {{ cr.rows }} ;;
    DEC LR7 1 ;;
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
{% endif %}
packed_ready:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR13 CR0 ;;
    INC LR10 128 ; INC LR13 126 ;;
    ADD LR11 LR10 LR10 ; ADD LR12 LR11 LR10 ;;
{% for j in range(c) %}
    LD.MULT.CYCLIC LR9 {{ cr.packed }} {{ slots[j] }}{% if j > 0 %} ; INC LR9 1{% endif %} ;;
{% endfor %}
    SET LR8 CR0 ; SET LR9 {{ cr.tiles }} ;;
    DEC LR8 1 ;;
packed_tile:
    INC LR8 1 ; LD.MULT R1 LR8 {{ cr.w }} ; SET LR6 CR0 ;;
    MULT.VE LR10 {{ 'CR1' if bias else 'CR0' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.w }} ; DEC LR6 1 ;;
dot_loop:
    {{ dot(false) }}
    {{ dot(true) }}
    DEC LR14 1 ; BEQ LR14 CR1 finished ;;
{% if stride %}
    B stride_row ;;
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
