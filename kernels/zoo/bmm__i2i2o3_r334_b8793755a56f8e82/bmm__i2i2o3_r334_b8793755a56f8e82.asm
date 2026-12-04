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

{# Two 8-lane scatters transpose a full 128-column tile. The temporary
   rows contain eight consecutive K slices, each with eight columns. #}
{% macro scatter(load, update, store='') %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.outds }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD6 LRD8 0 ; {{ load }} {{ update }} {{ store }} ;;
{% endmacro %}
transpose:
    SET LR1 {{ cr.rows }}.H ; SET LR3 {{ cr.heads }}.L ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
transpose_tile:
    SET LR6 LR12 ; SET LR7 LR13 ; SET LR11 CR0 ;;
    ADDB LRD6 LR2 ;;
scatter_blocks:
    LD.MULT R0 LR4 {{ cr.in1 }} ; SET LR10 LR4 ;;
{% for block in range(16) %}
{% for col in range(8) %}
{% set last = block == 15 and col == 7 %}
    {{ scatter('' if last else 'LD.MULT R0 LR10 ' ~ cr.in1 ~ ' ;', ('SET LR8 LR14 ; SET LR9 LR15 ;' if col == 0 else 'ADDBI LRD8 1 ;') ~ ' ADD LR10 LR10 ' ~ cr.rowsteps ~ '.H ;' ~ (' INC LR11 1 ;' if col == 7 else ''), ('ACTIVATE.QUANTIZE identity ' ~ cr.dotds ~ '.L ' ~ cr.qf_in1 ~ '.L ' ~ cr.blocks ~ ' LR11 ;') if col == 7 else '') }}
{% endfor %}
{% endfor %}
    ADDBI LRD6 8 ; BLT.S LR11 {{ cr.cols }}.H scatter_blocks ;;
    SET LR4 LR10 ; SET LR10 CR1 ;;
gather_block:
    SET LR6 LR12 ; SET LR7 LR13 ; SET LR11 {{ cr.heads }}.H ;;
gather_slice:
    LD.MULT R0 LR10 {{ cr.blocks }} ;;
{% for block in range(16) %}
    {{ scatter('LD.MULT R0 LR10 ' ~ cr.blocks ~ ' ;' if block < 15 else '', ('SET LR8 LR12 ; SET LR9 LR13 ;' if block == 0 else 'ADDBI LRD8 8 ;') ~ (' INC LR10 1 ;' if block < 15 else ' INC LR5 1 ; DEC LR11 1 ;'), ('ACTIVATE.QUANTIZE identity ' ~ cr.outds ~ '.L ' ~ cr.qf_in1 ~ '.L ' ~ cr.packed ~ ' LR5 ;') if block == 15 else '') }}
{% endfor %}
    BEQ LR11 CR0 gather_next ;;
    DEC LR10 15 ; ADDBI LRD6 8 ; B gather_slice ;;
gather_next:
    INC LR10 1 ;;
    BGE.S {{ cr.cols }}.H LR10 gather_block ;;
    BLT.S LR4 LR1 transpose_tile ;;
    DEC LR3 1 ; BEQ LR3 CR1 outer_start ;;
    SUB LR4 LR4 {{ cr.rows }}.H ; BEQ LR2 CR0 transpose_odd ;;
    INC LR4 1 ; INC LR1 1 ; SET LR2 CR0 ; B transpose_tile ;;
transpose_odd:
    INC LR2 64 ; B transpose_tile ;;

{# Each transposed key row supplies all 128 output columns at one K. #}
{% macro outer(first=false, last=false, branch='') %}
    MULT.RC.VE LR0 {{ 'LR15' if last else 'LR13' }} 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
    {% if not last %} LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ; INC LR13 1 ; {% endif %}
    {% if last %} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; {% endif %}
    {{ branch }} ;;
{% endmacro %}
outer_start:
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.heads }}.L ;;
    SET LR6 CR0 ; SET LR9 CR0 ; SET LR14 {{ cr.cols }}.H ;;
    DEC LR9 1 ; DEC LR6 1 ;;
outer_head:
    SET LR7 LR1 ; SET LR8 {{ cr.rows }}.L ; SET LR15 LR2 ;;
    INC LR15 63 ;;
outer_row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR10 LR6 ; SET LR11 {{ cr.cols }}.L ;;
outer_tile:
    LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ; SUB LR13 LR2 CR1 ; SET LR12 {{ cr.dotds }}.H ;;
    {{ outer(first=true, branch='DEC LR12 2 ; BEQ LR11 LR14 outer_final_reduce') }}
outer_reduce:
    {{ outer(branch='DEC LR12 1 ; BLT.S CR1 LR12 outer_reduce') }}
    {{ outer(last=true, branch='DEC LR11 128 ; B outer_tile') }}
outer_final_reduce:
    {{ outer(branch='DEC LR12 1 ; BLT.S CR1 LR12 outer_final_reduce') }}
    {{ outer(last=true, branch='ADD LR7 LR7 ' ~ cr.rowsteps ~ '.L ; DEC LR8 1 ; BNE LR8 CR1 outer_row') }}
    SET LR6 LR10 ;;
    {{ next_head('outer_head') }}
outer_head_done:
    HALT ;;
