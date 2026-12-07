    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BNE {{ cr.cols }}.H CR0 transpose ;;
    SET LR3 {{ cr.heads }}.L ; SET LR6 CR0 ; SET LR14 CR0 ;;
    SET LR15 {{ cr.rowsteps }}.H ; INC LR14 128 ;;
pack_head:
    SET LR4 LR1 ; SET LR5 {{ cr.cols }}.L ;;
pack_row:
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR6 ;;
    INC LR6 1 ; ADD LR4 LR4 LR15 ; DEC LR5 1 ; BNE LR5 CR1 pack_row ;;
{% macro next_head(target) %}
    ADD LR2 LR2 {{ cr.dotds }}.H ; DEC LR3 1 ; BEQ LR3 CR1 {{ target }}_done ;;
    {% if in0_d0 == 2 %}
    SET LR12 CR0 ; INC LR12 {{ b // 2 }} ;;
    BNE LR3 LR12 {{ target }}_same_batch ;;
    {% for i in range(((m - 1) * ((in0_d2 + 127) // 128) + 254) // 255) %}
    INC LR1 {{ [255, (m - 1) * ((in0_d2 + 127) // 128) - i * 255] | min }} ;;
    {% endfor %}
    {{ target }}_same_batch:
    {% endif %}
    BLT.S LR2 LR14 {{ target }} ;;
    DEC LR2 128 ; INC LR1 1 ; B {{ target }} ;;
{% endmacro %}
    {{ next_head('pack_head') }}
pack_head_done:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.heads }}.L ;;
    SET LR6 CR0 ; SET LR9 CR0 ; SET LR15 CR1 ;;
    INC LR15 1 ;;
compute_head:
    SET LR7 LR1 ; SET LR8 {{ cr.rows }}.L ;;
compute_row:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; SET LR10 LR6 ; SET LR11 {{ cr.cols }}.L ;;
tile:
    SET LR12 LR11 ; SET LR13 CR0 ;;
    BLT.S LR11 LR14 tile_ready ;;
    SET LR12 LR14 ;;
tile_ready:
    LD.MULT R0 LR10 {{ cr.packed }} ; DEC LR13 1 ; BEQ LR12 CR1 last_dot ;;
{% macro dot() %}
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.dotds }}.L
{%- endmacro %}
dot_loop:
    {{ dot() }} ; INC LR10 1 ; INC LR13 1 ; DEC LR12 1 ; LD.MULT R0 LR10 {{ cr.packed }} ; BNE LR12 LR15 dot_loop ;;
last_dot:
    {{ dot() }} ; INC LR10 1 ; INC LR13 1 ; BLT.S LR14 LR11 full_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; ADD LR7 LR7 {{ cr.rowsteps }}.L ; DEC LR8 1 ; BNE LR8 CR1 compute_row ;;
    ADD LR6 LR6 {{ cr.cols }}.L ;;
    {{ next_head('compute_head') }}
compute_head_done:
    HALT ;;
full_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; DEC LR11 128 ; B tile ;;

{# Exchange two K bits at a time with four token rows, then one bit
   at a time with two rows. The last stage writes natural K order. #}
{% macro move(reg, delta) -%}
{% if delta > 0 %} INC {{ reg }} {{ delta }} ; {% elif delta < 0 %} DEC {{ reg }} {{ -delta }} ; {% endif %}
{%- endmacro %}
{% macro stride(src, dst, h, v, update, store='', load=true) %}
    {% if load %} LD.MULT R0 LR6 {{ src }} ; {% endif %} MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.L {{ cr.qf_in1 }}.L ;
    ACC.STRIDE {{ 64 if src == cr.in1 else 16 }} {{ h }} {{ v }} LR8 ; {{ update }}
    {% if store %} ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ cr.qf_in1 }}.L {{ dst }} {{ store }} ; {% endif %} ;;
{% endmacro %}
transpose:
    SET LR1 {{ cr.rows }}.H ; SET LR4 CR0 ;;
    SET LR5 CR0 ; SET LR2 CR0 ;;
    SUB LR2 LR2 {{ cr.rowsteps }}.H ;;
    SUB LR2 LR2 {{ cr.rowsteps }}.H ;;
    SUB LR2 LR2 {{ cr.rowsteps }}.H ;;
transpose_tile:
    SUB LR6 LR4 {{ cr.rowsteps }}.H ; SET LR7 CR0 ; SET LR9 CR0 ;;
    DEC LR7 1 ; INC LR9 31 ;;
stride_first:
    LD.MULT R0 LR6 {{ cr.in1 }} ; ADD LR6 LR6 {{ cr.rowsteps }}.H ;;
{% for variant in range(4) %}
{% for token in range(4) %}
    {{ stride(cr.in1, cr.blocks, 'on_inv' if variant % 2 else 'on', 'on_inv' if variant >= 2 else 'on',
        ('' if token == 3 and variant == 3 else ('ADD LR6 LR6 ' ~ ('LR2' if token == 3 else cr.rowsteps ~ '.H') ~ ' ;')) ~
        ('SET LR8 CR0 ;' if token == 0 else 'INC LR8 1 ;') ~ ('INC LR7 1 ;' if token == 3 else ''),
        'LR7' if token == 3 else '', token != 3 or variant != 3) }}
{% endfor %}
{% endfor %}
    DEC LR9 1 ; BLT.S CR0 LR9 stride_first ;;
    ADD LR4 LR6 {{ cr.rowsteps }}.H ;;
{% for stage in range(2,5) %}
{% set ways = 4 if stage == 2 else 2 %}
{% set step = 4 if stage == 2 else (16 if stage == 3 else 32) %}
{% set ibase = 128 if stage == 3 else 0 %}
{% set obase = 128 - ibase %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    {{ move('LR6', ibase - 1 + (ways-1)*step) }} {{ move('LR7', obase-1) }} INC LR9 {{ 128//(ways*step)-1 }} ;;
stride_group_{{ stage }}:
    SET LR11 CR0 ;;
    INC LR11 {{ step-1 }} ;;
stride_stage_{{ stage }}:
    LD.MULT R0 LR6 {{ cr.blocks }} ; {{ move('LR6', 1-(ways-1)*step) }} ;;
{% for variant in range(ways) %}
{% for token in range(ways) %}
    {{ stride(cr.blocks, cr.blocks, 'on_inv' if variant % 2 else 'on', ('on_inv' if variant >= 2 else 'on') if stage == 2 else 'off',
       ('' if token == ways-1 and variant == ways-1 else move('LR6', step if token < ways-1 else -(ways-1)*step)) ~
       ('SET LR8 CR0 ;' if not token else ('INC LR8 1 ;' if ways == 4 else 'INC LR8 2 ;')) ~ ('INC LR7 1 ;' if token == ways-1 else ''), 'LR7' if token == ways-1 else '', token < ways-1 or variant < ways-1) }}
{% endfor %}
{% endfor %}
    DEC LR11 1 ; BLT.S CR0 LR11 stride_stage_{{ stage }} ;;
    INC LR6 {{ (ways-1)*step }} ; DEC LR9 1 ; BLT.S CR0 LR9 stride_group_{{ stage }} ;;
{% endfor %}
    SET LR6 CR0 ; SET LR7 LR5 ; SET LR9 CR1 ;;
    INC LR6 191 ;;
stride_final:
    LD.MULT R0 LR6 {{ cr.blocks }} ; DEC LR6 63 ;;
{# The stages consume feature bits (0,6), (1,5), 2, 3, 4.
   Undo that permutation in the store deltas, 64 features per trip. #}
{% for half in range(2) %}
{% for j in range(32) %}
{% set feature = (j%2)*16 + (j//2%2)*8 + (j//4%2)*4 + (j//8%2)*2 + (j//16)*32 + half %}
{% set p = (j+31)%32 %}
{% set prev = (p%2)*16 + (p//2%2)*8 + (p//4%2)*4 + (p//8%2)*2 + (p//16)*32 + half %}
    {{ stride(cr.blocks, cr.packed, 'on_inv' if j%2 else 'on', 'off', 'INC LR6 64 ; SET LR8 CR0 ;') }}
    {{ stride(cr.blocks, cr.packed, 'on_inv' if j%2 else 'on', 'off', ('' if half and j == 31 else move('LR6', -64+j%2)) ~ 'INC LR8 2 ;' ~ move('LR7', feature - (prev if j else (62 if half else 0))), 'LR7', not (half and j == 31)) }}
{% endfor %}
{% endfor %}
    INC LR7 1 ; DEC LR9 1 ; BLT.S CR0 LR9 stride_final ;;
    INC LR5 128 ;;
    BLT.S LR4 LR1 transpose_tile ;;
    SUB LR4 LR4 {{ cr.rows }}.H ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.rowsteps }}.H transpose_more ;;
    B outer_start ;;
transpose_more:
    INC LR1 1 ; B transpose_tile ;;

{# Keep the first two keys resident so each row can start without a
   streaming-key preload. The last MAC loads the next query row. #}
{% macro mac(slot, scalar, first=false) -%}
    MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
outer_start:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.heads }}.L ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR11 128 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    INC LR14 128 ;;
outer_head:
    SET LR6 LR4 ; ADD LR15 LR2 {{ cr.dotds }}.H ;;
    DEC LR15 1 ;;
outer_tile:
    LD.MULT.CYCLIC LR6 {{ cr.packed }} LR11 ; SET LR8 {{ cr.rows }}.L ; SET LR7 LR1 ; SUB LR9 LR5 {{ cr.heads }}.H ;;
    LD.MULT.CYCLIC LR6 {{ cr.packed }} LR14 ; INC LR6 1 ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
outer_row:
    {{ mac('LR11','LR2',true) }} SET LR10 LR6 ; SET LR13 LR2 ;;
    {{ mac('LR14','LR13') }} LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ; INC LR13 1 ; SET LR12 {{ cr.cols }}.H ;;
outer_reduce:
    {{ mac('LR0','LR13') }} LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ; INC LR13 1 ; DEC LR12 1 ; BLT.S CR1 LR12 outer_reduce ;;
    {{ mac('LR0','LR13') }} LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ; INC LR13 1 ; BEQ LR8 CR1 outer_last ;;
{% macro store_outer() -%}
    {{ mac('LR0','LR15') }} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; ADD LR9 LR9 {{ cr.heads }}.H ;
{%- endmacro %}
    {{ store_outer() }} LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR7 LR7 {{ cr.rowsteps }}.L ; DEC LR8 1 ; B outer_row ;;
outer_last:
    {{ store_outer() }} ;;
    {# LR5 is the current tile's first output row. #}
    INC LR5 1 ; INC LR6 127 ; ADD LR12 LR4 {{ cr.cols }}.L ;;
    BLT.S LR6 LR12 outer_tile ;;
    SET LR5 LR9 ; DEC LR3 1 ; BEQ LR3 CR1 outer_head_done ;;
    INC LR5 1 ;;
    ADD LR2 LR2 {{ cr.dotds }}.H ; ADD LR4 LR4 {{ cr.dotds }}.H ;;
    {% if in0_d0 == 2 %}
    SET LR12 CR0 ; INC LR12 {{ b // 2 }} ;;
    BNE LR3 LR12 outer_same_batch ;;
    {% for i in range(((m - 1) * ((in0_d2 + 127) // 128) + 254) // 255) %}
    INC LR1 {{ [255, (m - 1) * ((in0_d2 + 127) // 128) - i * 255] | min }} ;;
    {% endfor %}
    outer_same_batch:
    {% endif %}
    BLT.S LR2 LR11 outer_head ;;
    SUB LR4 LR6 LR2 ; INC LR1 1 ;;
    SET LR2 CR0 ; ADD LR4 LR4 {{ cr.dotds }}.H ;;
    B outer_head ;;
outer_head_done:
    HALT ;;
