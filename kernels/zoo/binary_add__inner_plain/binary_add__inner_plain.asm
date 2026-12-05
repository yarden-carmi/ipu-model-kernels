{% if in0_d1 % 128 == 0 and in0_d2 % 128 == 0 %}
// Pack a 16-column by 8-row tile into one scratch row, with y contiguous.
// The paired power-of-two factors keep tiny inputs out of the FP32
// subnormal range during the scratch store, then undo the scaling on read.
{% macro transpose_column(col) %}
    MULT.VE LR0 {{ cr.tile_up_or_tail }} 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD4 0 ; ADD LR6 LR6 {{ cr.blocks }} {% if col < 15 %}; LD.MULT R0 LR6 {{ cr.in1 }}{% endif %} {% if col %}; ADDBI LRD4 8{% else %}; SET LR4 LR14 ; SET LR5 LR15{% endif %} {% if col == 15 %}; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in1 }}.L {{ cr.transpose }} LR1{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 16 ;;
transpose_batch:
    SET LR9 LR8 ; ADD LR13 LR8 {{ cr.blocks }} ;;
transpose_block:
    SET LR2 LR14 ; SET LR3 LR15 ; SET LR11 CR0 ;;
transpose_group:
    SET LR6 LR9 ; ADD LR7 LR9 {{ cr.batch_stride }} ;;
transpose_tile:
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
{% for col in range(16) %}
    {{ transpose_column(col) }}
{% endfor %}
    INC LR1 1 ; BLT.S LR6 LR7 transpose_tile ;;
    ADDBI LRD2 8 ;;
    INC LR11 1 ;;
    BLT.S LR11 LR10 transpose_group ;;
    INC LR9 1 ;;
    BLT.S LR9 LR13 transpose_block ;;
    ADD LR8 LR8 {{ cr.batch_stride }} ;;
    BLT.S LR8 {{ cr.rows }} transpose_batch ;;

    // Source indices for one transposed row: y + 8 * [0..7].
    SET LR8 LR14 ; SET LR9 LR15 ; SET LR1 CR0 ;;
{% for i in range(3) %}
    ADD LR8 LR8 LR8 ; ADD LR9 LR9 LR9 ;;
{% endfor %}
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 8 ;;
add_row:
    SET LR2 LR8 ; SET LR3 LR9 ; SET LR6 LR7 ;;
    SET LR13 {{ cr.in0_d2 }} ;;
add_chunk:
    SET LR4 LR14 ; SET LR5 LR15 ;;
{% for tile in range(8) %}
    // Pull 16 columns for this y out of the tile in two eight-lane reshapes.
    LD.MULT R0 LR6 {{ cr.transpose }} {% if tile > 0 %}; ADDBI LRD2 -64 ; ADDBI LRD4 8{% endif %} ;;
    MULT.VE LR0 {{ cr.tile_down_or_height }} 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD4 0 ; INC LR6 1 ;;
    MULT.VE LR0 {{ cr.tile_down_or_height }} 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD2 LRD4 0 ; ADDBI LRD2 64 ; ADDBI LRD4 8 ;;
{% endfor %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADDBI LRD2 -64 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; DEC LR13 128 ;;
    BNE LR13 CR0 add_chunk ;;
    INC LR10 1 ; ADDBI LRD8 1 ;;
    BEQ LR1 {{ cr.rows }} tiled_done ;;
    BLT.S LR10 LR11 add_row ;;
    SET LR7 LR6 ; SET LR10 CR0 ; ADDBI LRD8 -8 ; B add_row ;;
tiled_done:
    HALT ;;
{% else %}
{% macro finish(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}

{% macro scatter() %}
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 7
{% endmacro %}

    SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    SET LR7 CR0 ;;
    INC LR14 128 ;;
row:
    // LR8 is the batch base, LR9 the d1 block, LR6 the lane.
    ADD LR12 LR8 LR9 ; SET LR10 {{ cr.in0_d2 }} ;;
chunk:
    // Split off the final gather so the pipeline never reads past a chunk.
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR1 ;;
    SET LR13 LR14 ; BLT.S LR14 LR10 bound ;;
    SET LR13 LR10 ;;
bound:
    SUB LR10 LR10 LR13 ; DEC LR13 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ;;
    BEQ LR13 CR0 last ;;
    // Lane zero needs no destination increment. Prime lane one here.
    {{ scatter() }} ; ADD LR12 LR12 {{ cr.blocks }} ; INC LR11 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ; BEQ LR13 CR1 last_inc ;;
gather:
    // ACC sees the incremented destination; the branch sees the old count.
    {{ scatter() }} ; ADD LR12 LR12 {{ cr.blocks }} ; ADDBI LRD2 1 ; INC LR11 1 ; LD.MULT R0 LR12 {{ cr.in1 }} ; BLT.S LR11 LR13 gather ;;
last_inc:
    ADDBI LRD2 1 ;;
last:
    {{ scatter() }} ; ADD LR12 LR12 {{ cr.blocks }} ; LD.MULT R0 LR5 {{ cr.in0 }} ; BEQ LR10 CR0 tail ;;
    {{ finish('CR15') }}
    B chunk ;;
tail:
    {{ finish(cr.tile_up_or_tail) }}
    BEQ LR5 {{ cr.rows }} done ;;
    INC LR6 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.tile_down_or_height }} batch ;;
    BLT.S LR6 LR14 row ;;
    SET LR6 CR0 ; INC LR9 1 ;;
    B row ;;
batch:
    ADD LR8 LR8 {{ cr.batch_stride }} ; SET LR9 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    B row ;;
done:
    HALT ;;
{% endif %}
