{# Pack four pixels into one row by selecting one quarter of each source.
   Repeat the same primitive on those rows to pack sixteen pixels.
   The first row is already in R0. The store word loads the first row
   of the next pack, except on the peeled final pack of each phase. #}
{% macro pack_four(width, h, v, input, step, next_row, branch='') %}
{% for i in range(4) %}
    MULT.VE LR0 {{ cr.tile_up if input == cr.in0 else 'CR1' }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 ~ '.L' if input == cr.in0 else cr.batch_and_tile ~ '.H' }} ; ACC.STRIDE {{ width }} {{ h }} {{ v }} LR4
    {%- if i == 0 %} ; SET LR4 CR0 ; INC LR7 1{% else %} ; INC LR4 1{% endif %}
    {%- if i < 3 %} ; LD.MULT R0 LR6 {{ input }} ; {{ step }}{% endif %}
    {%- if i == 3 %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.batch_and_tile }}.H {{ cr.tiles }} LR7{{ next_row }}{{ branch }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro finish_channel(c) %}
{% for j in range(16) %}
    MULT.VE LR0 {{ cr.tile_down }} 0 LR0 {{ cr.active }}.L {{ cr.batch_and_tile }}.H ; ACC.RESHAPE LRD2 LRD4 0
    {%- if j == 0 and c > 0 %} ; ADDBI LRD2 -63 ; ADDBI LRD4 -120
    {%- elif j > 0 %} ; ADDBI LRD4 8 ; ADDBI LRD2 {{ 64 if j % 2 else -64 }}{% endif %}
    {%- if j % 2 == 1 and j < 15 %} ; INC LR7 16 ; LD.MULT R0 LR7 {{ cr.tiles }}{% endif %}
    {%- if c > 0 and j in [2, 4, 6, 8] %} ; ADD LR10 LR10 {{ cr.chunks }}.H{% endif %}
    {%- if c == 7 and j == 12 %} ; INC LR1 1{% endif %}
    {%- if c == 7 and j == 14 %} ; SET LR7 LR1{% endif %}
    {%- if c == 7 and j == 15 %} ; INC.MODP2 LR7 LR0 2{% endif %}
    {%- if j == 15 %} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10{% if c < 7 %} ; LD.MULT R0 LR1 {{ cr.tiles }} ; SET LR7 LR1{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}

{# Exchange the bottom lane bit with one bit of the pixel-group row index.
   Keep both input rows in R0/R1 for the even and odd outputs, and
   prefetch the next R0 while consuming the current odd half. #}
{% macro exchange(g, distance, src, dst) %}
    SET LR1 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR1 {{ dst + g }} ; INC LR5 {{ dst + g + distance }} ; INC LR6 {{ dst + g + distance - 1 }} ;;
    SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 {{ src + g }} ; INC LR3 {{ src + g + distance }} ; LD.MULT R0 LR2 {{ cr.tiles }} ;;
exchange_{{ distance }}_{{ g }}:
{% for odd in range(2) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.batch_and_tile }}.H ; ACC.STRIDE 64 {{ 'on_inv' if odd else 'on' }} off LR0{% if not odd %} ; LD.MULT R1 LR3 {{ cr.tiles }}{% else %} ; INC LR1 1 ; INC LR2 1 ; INC LR6 1 ; LD.MULT R0 LR2 {{ cr.tiles }}{% endif %} ;;
    MULT.VE LR10 CR1 0 LR0 {{ cr.active }}.L {{ cr.batch_and_tile }}.H ; ACC.STRIDE 64 {{ 'on_inv' if odd else 'on' }} off LR4 ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.batch_and_tile }}.H {{ cr.tiles }} {{ 'LR6' if odd else 'LR1' }}{% if odd %} ; INC LR3 1 ; BLT.S LR1 LR5 exchange_{{ distance }}_{{ g }}{% endif %} ;;
{% endfor %}
{% endmacro %}

{# Sweep the 16 adjacent scratch pairs before advancing the row block.
   In output order, step by one channel within each quartet and by 29
   channels between quartets. The second half is 16 channels away. #}
{% macro store_pair(p) %}
{% for odd in range(2) %}
    MULT.VE LR0 {{ cr.tile_down }} 0 LR0 {{ cr.active }}.L {{ cr.batch_and_tile }}.H ; ACC.STRIDE 64 {{ 'on_inv' if odd else 'on' }} off LR0 ; LD.MULT R0 LR6 {{ cr.tiles }}{% if odd %} ; INC LR1 1{% endif %} ;;
    MULT.VE LR0 {{ cr.tile_down }} 0 LR0 {{ cr.active }}.L {{ cr.batch_and_tile }}.H ; ACC.STRIDE 64 {{ 'on_inv' if odd else 'on' }} off LR4 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ 'LR7' if odd else 'LR10' }}
    {%- if not odd %} ; ADD LR7 LR10 LR3 ; LD.MULT R0 LR1 {{ cr.tiles }}
    {%- elif p == 15 %} ; INC LR6 1 ; ADD LR11 LR11 LR2 ; INC LR5 1 ; BLT.S LR5 CR0 store_pairs
    {%- else %} ; INC LR6 1 ; LD.MULT R0 LR1 {{ cr.tiles }} ; ADD LR10 LR10 {{ cr.stride_lo if p % 4 == 3 else cr.chunks ~ '.H' }}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro transpose_pixel(tile, i) %}
    MULT.VE LR0 {{ cr.tile_up }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 0 ; ADD LR6 LR6 {{ cr.chunks }}.L
    {%- if i != 0 %} ; ADDBI LRD4 1{% endif %}
    {%- if i == 0 and tile != 0 %} ; ADDBI LRD4 -7 ; INC LR7 1{% endif %}
    {%- if i < 7 or tile < 15 %} ; LD.MULT R0 LR6 {{ cr.in0 }}{% else %} ; LD.MULT R0 LR0 {{ cr.tiles }}{% endif %}
    {%- if i == 7 %} ; ACTIVATE.QUANTIZE identity {{ cr.active }}.H {{ cr.qf_out0 }}.L {{ cr.tiles }} LR7{% endif %} ;;
{% endmacro %}
{% macro join_tile(i, subsequent) %}
    MULT.VE LR0 {{ cr.tile_down }} 0 LR0 {{ cr.active }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD2 LRD4 0
    {%- if i != 0 %} ; ADDBI LRD4 8{% endif %}
    {%- if i == 0 and subsequent %} ; ADDBI LRD2 8 ; ADDBI LRD4 -120{% endif %}
    {%- if i == 1 and subsequent %} ; ADD LR10 LR10 {{ cr.chunks }}.H{% endif %}
    {%- if i == 0 %} ; SET LR7 CR1{% elif i < 15 %} ; INC LR7 1{% endif %}
    {%- if i < 15 %} ; LD.MULT R0 LR7 {{ cr.tiles }}{% else %} ; LD.MULT R0 LR0 {{ cr.tiles }} ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR6 6{% if subsequent %} ; BLT.S LR6 {{ cr.batch_and_tile }}.H join_channel{% endif %}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR11 CR0 ; SET LR14 CR0 ; BEQ {{ 'LR0' if in0_d1 == 64 else 'LR14' }} CR0 full ;;
    SET LR15 CR0 ;;
batch:
    SET LR9 LR15 ; SET LR13 CR0 ;;
channel_group:
    SET LR8 LR9 ; SET LR12 CR1 ;;
pixel_chunk:
    SET LR6 LR8 ; SET LR7 LR13 ;;
    INC.MODP2 LR7 LR0 7 ; SET LR2 {{ cr.linear_lo }} ; SET LR3 {{ cr.linear_hi }} ;;
    ADDB LRD2 LR7 ;;
    SET LR7 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR4 {{ cr.stride_lo }} ; SET LR5 {{ cr.stride_hi }} ;;
{% for tile in range(16) %}
{% for i in range(8) %}{{ transpose_pixel(tile, i) }}{% endfor %}
{% endfor %}
    SET LR8 LR6 ; SET LR6 CR0 ; SET LR10 LR11 ;;
    SET LR2 {{ cr.linear_lo }} ; SET LR3 {{ cr.linear_hi }} ; SET LR4 {{ cr.linear_lo }} ;;
    SET LR5 {{ cr.linear_hi }} ;;
{% for i in range(16) %}{{ join_tile(i, false) }}{% endfor %}
join_channel:
{% for i in range(16) %}{{ join_tile(i, true) }}{% endfor %}
    ADD LR10 LR10 {{ cr.chunks }}.H ; INC LR11 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.chunks }}.H pixel_chunk ;;
    SUB LR11 LR10 LR12 ;;
    INC LR11 2 ; INC LR13 8 ; BGE.S LR13 LR1 next_batch ;;
    SET LR6 LR13 ;;
    INC.MODP2 LR6 LR0 7 ;;
    BNE LR6 CR0 channel_group ;;
    INC LR9 1 ; BEQ LR0 CR0 channel_group ;;
next_batch:
    SUB LR8 LR8 LR9 ;;
    ADD LR15 LR15 LR8 ; INC LR14 1 ; BLT.S LR14 {{ cr.batch_and_tile }}.L batch ;;
    HALT ;;

full:
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
full_batch:
    SET LR15 CR0 ;;
full_pixel:
    SET LR13 CR0 ; SET LR11 LR9 ;;
full_chunk:
    ADD LR12 LR8 LR13 ; SET LR7 CR0 ; SET LR1 CR0 ;;
    SET LR6 LR12 ; INC LR1 {{ 124 if in0_d1 == 64 else 126 }} ; DEC LR7 1 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
pack_pixels:
{# Rows 0..127: four pixels per row, split by channel bits 0 and 6. #}
{% if in0_d1 == 64 %}
{% for p in range(2) %}
    {{ pack_four(64, 'on_inv' if p else 'on', 'on', cr.in0, 'ADD LR6 LR6 ' ~ cr.chunks ~ '.L', (' ; SET LR6 LR12' if p == 0 else ' ; ADD LR12 LR6 ' ~ cr.chunks ~ '.L ; ADD LR6 LR6 ' ~ cr.chunks ~ '.L') ~ ' ; LD.MULT R0 LR6 ' ~ cr.in0) }}
{% endfor %}
    INC LR7 2 ; BLT.S LR7 LR1 pack_pixels ;;
    SET LR6 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR6 {{ cr.tiles }} ;;
    INC LR1 240 ;;
pack_groups_64:
{% for p in range(8) %}
    {% set source = p % 2 %}
    {% set next_source = (p + 1) % 2 %}
    {% set step = 'INC LR6 3' if p == 7 else 'DEC LR6 ' ~ (12 + source - next_source) %}
    {{ pack_four(16, 'on_inv' if (p // 2) % 2 else 'on', 'on_inv' if (p // 4) % 2 else 'on', cr.tiles, 'INC LR6 4', ' ; ' ~ step ~ ' ; LD.MULT R0 LR6 ' ~ cr.tiles) }}
{% endfor %}
    INC LR7 8 ; BLT.S LR7 LR1 pack_groups_64 ;;
    SET LR1 CR0 ; SET LR6 LR11 ;;
    INC LR1 128 ;;
{% else %}
{% for p in range(4) %}
    {{ pack_four(64, 'on_inv' if p % 2 else 'on', 'on_inv' if p // 2 else 'on', cr.in0, 'ADD LR6 LR6 ' ~ cr.chunks ~ '.L', (' ; SET LR6 LR12' if p < 3 else ' ; ADD LR12 LR6 ' ~ cr.chunks ~ '.L ; ADD LR6 LR6 ' ~ cr.chunks ~ '.L') ~ ' ; LD.MULT R0 LR6 ' ~ cr.in0, ' ; BEQ LR7 LR1 pack_pixels_last' if p == 2 else (' ; BEQ LR0 CR0 pack_pixels' if p == 3 else '')) }}
{% endfor %}
pack_pixels_last:
    {{ pack_four(64, 'on_inv', 'on_inv', cr.in0, 'ADD LR6 LR6 ' ~ cr.chunks ~ '.L', ' ; ADD LR12 LR6 ' ~ cr.chunks ~ '.L') }}
    SET LR6 CR0 ; INC LR1 128 ; LD.MULT R0 LR6 {{ cr.tiles }} ;;
pack_groups:
{# Rows 128..255: split on channel bits 1 and 5 as well. A row holds
   sixteen pixels for eight channels spaced four output rows apart. #}
{% for p in range(16) %}
    {% set source = (p // 8) * 2 + p % 2 %}
    {% set next_source = ((p + 1) // 8) * 2 + (p + 1) % 2 %}
    {% set step = 'INC LR6 1' if p == 15 else 'DEC LR6 ' ~ (12 + source - next_source) %}
    {{ pack_four(16, 'on_inv' if (p // 2) % 2 else 'on', 'on_inv' if (p // 4) % 2 else 'on', cr.tiles, 'INC LR6 4', ' ; ' ~ step ~ ' ; LD.MULT R0 LR6 ' ~ cr.tiles, ' ; BEQ LR7 LR1 pack_groups_last' if p == 14 else (' ; BEQ LR0 CR0 pack_groups' if p == 15 else '')) }}
{% endfor %}
pack_groups_last:
    {{ pack_four(16, 'on_inv', 'on_inv', cr.tiles, 'INC LR6 4', ' ; SET LR1 CR0 ; SET LR6 LR11') }}
{% endif %}
{% if in0_d1 == 64 %}
join_phase:
{# Unroll the eight channels: each row load feeds two eight-lane reshapes. #}
    SET LR2 {{ cr.stride_lo }} ; SET LR3 {{ cr.stride_hi }} ; SET LR4 {{ cr.linear_lo }} ; LD.MULT R0 LR1 {{ cr.tiles }} ;;
    SET LR5 {{ cr.linear_hi }} ; SET LR7 LR1 ; SET LR10 LR6 ;;
{% for c in range(8) %}{{ finish_channel(c) }}{% endfor %}
    ADD LR6 LR6 {{ cr.chunks }}.H ; SET LR3 CR0 ;;
    INC LR3 {{ 136 if in0_d1 == 64 else 144 }} ; BNE LR7 CR0 join_phase ;;
    ADD LR6 LR10 {{ cr.chunks }}.H ; BLT.S LR1 LR3 join_phase ;;
{% else %}
    SET LR10 CR0 ; SET LR4 CR0 ;;
    INC LR10 128 ; INC LR4 2 ;;
{% for g in range(0, 128, 32) %}{{ exchange(g, 16, 128, 0) }}{% endfor %}
{% for g in range(0, 128, 64) %}{{ exchange(g, 32, 0, 128) }}{% endfor %}
    SET LR2 {{ cr.chunks }}.H ;;
    ADD LR2 LR2 LR2 ;;
    ADD LR2 LR2 LR2 ;;
    ADD LR3 LR2 LR2 ;;
    ADD LR3 LR3 LR3 ; SET LR1 CR0 ; SET LR6 CR0 ;;
    INC LR1 128 ; INC LR6 192 ; SET LR5 CR0 ;;
    DEC LR5 3 ;;
store_pairs:
    SET LR10 LR11 ; LD.MULT R0 LR1 {{ cr.tiles }} ;;
{% for p in range(16) %}{{ store_pair(p) }}{% endfor %}
    ADD LR6 LR7 {{ cr.chunks }}.H ;;
{% endif %}
    INC LR13 1 ; SET LR11 LR6 ;;
    BLT.S LR13 {{ cr.chunks }}.L full_chunk ;;
    SUB LR8 LR12 LR13 ;;
    INC LR8 1 ; INC LR9 1 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.chunks }}.H full_pixel ;;
    SUB LR9 LR11 LR15 ;;
    INC LR9 1 ; INC LR14 1 ; BLT.S LR14 {{ cr.batch_and_tile }}.L full_batch ;;
    HALT ;;
