{% macro load_lut() %}
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
{% endmacro %}
{% macro full_dot_block(block) %}
    LD.MULT.CYCLIC LR5 {{ cr.transpose }} LR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ; INC LR5 128 ; LD.MULT R0 LR3 {{ cr.w }} ;;
full_channel_{{ block }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR4 {{ f }} ; INC LR4 1 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ; BLT.S LR4 LR8 full_channel_{{ block }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR4 {{ f }} ; INC LR4 1 ; INC LR3 1 ;;
{% endmacro %}
{% if k <= 512 and k % 128 == 0 %}
{% set blocks = 3 if k == 384 else 4 %}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    {% if n % 128 == 0 %}DEC LR10 1 ;;{% endif %}
    {{ load_lut() }}
    SET LR0 CR0 ; SET LR15 LR8 ; SET LR11 CR0 ;;
    INC LR11 128 ; SET LR12 {{ cr.pitch }} ; DEC LR15 1 ;;
    ADD LR12 LR12 LR12 ;;
    ADD LR12 LR12 {{ cr.pitch if blocks == 3 else 'LR12' }} ;;
dot_batch:
    SET LR14 {{ cr.m }} ;;
    DEC LR14 1 ;;
m_block:
    SET LR1 CR0 ;;
pixel_gather:
    # Gather one pixel's K values directly into the FP32 accumulator. Each
    # residue block is quantized once, then reused across the output tiles.
    SET LR3 LR2 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 {{ blocks - 1 }} ;;
gather_start:
    SET LR4 LR3 ; SET LR7 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR1 CR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 {{ k // blocks - 3 }} ;;
    MULT.EE LR1 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.RESHAPE LRD0 LRD6 7 ; ADD LR4 LR4 LR12 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
gather:
    MULT.EE LR1 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.RESHAPE LRD0 LRD6 7 ; ADDBI LRD6 1 ; DEC LR5 1 ; ADD LR4 LR4 LR12 ; LD.MULT R0 LR4 {{ cr.in0 }} ; BNE LR5 CR0 gather ;;
gather_last:
    MULT.EE LR1 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.RESHAPE LRD0 LRD6 7 ; ADDBI LRD6 1 ; ACTIVATE.QUANTIZE identity {{ f }} {{ qi }} {{ cr.transpose }} LR9 ; ADD LR3 LR3 {{ cr.pitch }} ; DEC LR8 1 ; BEQ LR8 CR0 dot_pixel ;;
    INC LR9 128 ; B gather_start ;;
dot_pixel:
    SET LR3 CR0 ; SET LR7 LR13 ; SET LR6 CR0 ; LD.MULT R1 LR13 {{ cr.b }} ;;
    DEC LR7 1 ; SET LR9 LR12 ;;
    {% if n % 128 == 0 %}
    SET LR8 CR0 ;;
    INC LR8 125 ;;
dot_tile:
    LD.MULT.CYCLIC LR6 {{ cr.b }} LR0 ; SET LR5 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; INC LR6 1 ;;
    # Each full tile has contiguous weight rows across all K residues.
    {% for block in range(blocks) %}
    {{ full_dot_block(block) }}
    {% endfor %}
    MULT.VE LR11 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.MAX ;;
    ACTIVATE.QUANTIZE generic {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR7 1 ; BNE LR7 CR0 dot_tile ;;
    INC LR1 1 ; DEC LR14 1 ; BEQ LR14 CR0 dot_batch_end ;;
    SET LR12 LR9 ; BLT.S LR1 LR11 pixel_gather ;;
    {% else %}
dot_tile:
    LD.MULT.CYCLIC LR6 {{ cr.b }} LR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; INC LR8 {{ blocks - 1 }} ;;
    SET LR12 CR0 ;;
    INC LR12 125 ; BNE LR7 CR0 dot_block ;;
    SET LR12 CR0 ;;
    {% set live = (n - 1) % 128 + 1 %}
    {% if live <= 2 %}
    DEC LR12 1 ;;
    {% elif live > 3 %}
    INC LR12 {{ live - 3 }} ;;
    {% endif %}
dot_block:
    LD.MULT.CYCLIC LR5 {{ cr.transpose }} LR0 ; SET LR4 CR0 ;;
    LD.MULT R0 LR3 {{ cr.w }} ; DEC LR4 1 {% if live == 1 %}; BEQ LR7 CR0 dot_last{% endif %} ;;
dot_channel:
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR4 {{ f }} ; INC LR4 1 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ; BLT.S LR4 LR12 dot_channel ;;
dot_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR4 {{ f }} ; INC LR4 1 ; INC LR5 128 ; DEC LR8 1 ; BEQ LR8 CR0 dot_store ;;
    ADD LR3 LR3 LR11 ;;
    SUB LR3 LR3 LR4 ; B dot_block ;;
dot_store:
    MULT.VE LR11 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.MAX ; ADD LR3 LR3 LR11 ; BEQ LR7 CR0 dot_tail ;;
    ACTIVATE.QUANTIZE generic {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR6 1 ; DEC LR7 1 ; SUB LR3 LR3 LR4 ;;
    INC LR10 1 ; B dot_tile ;;
dot_tail:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR1 1 ; DEC LR14 1 ; BEQ LR14 CR0 dot_batch_end ;;
    INC LR10 1 ; SET LR12 LR9 ; BLT.S LR1 LR11 pixel_gather ;;
    {% endif %}
m_block_next:
    INC LR2 1 ; B m_block ;;
dot_batch_end:
    {% if n % 128 != 0 %}INC LR10 1 ; {% endif %}ADD LR2 LR2 {{ cr.batch_step }} ; DEC LR15 1 ; BNE LR15 CR0 dot_restart ;;
    HALT ;;
dot_restart:
    SET LR12 LR9 ; B dot_batch ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    DEC LR10 1 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
    {{ load_lut() }}
    SET LR0 CR0 ; SET LR15 LR8 ;;
    DEC LR15 1 ;;
batch:
    SET LR14 {{ cr.m }} ; SET LR1 LR12 ;;
    DEC LR14 1 ;;
pixel:
    INC LR1 1 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    SET LR7 LR13 ; DEC LR5 1 ;;
    DEC LR7 1 ;;
tile:
    # Seed with bias and prime the first activation row in R0.
    LD.MULT.CYCLIC LR11 {{ cr.b }} LR0 ; SUB LR4 LR2 {{ cr.pitch }} ; SET LR6 {{ cr.k }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR6 1 ; INC LR11 1 ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
tap:
    # Each MAC consumes R0 before its load replaces it with the next tap.
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 ; BEQ LR6 CR0 last_tap ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR6 1 ; ADD LR4 LR4 {{ cr.pitch }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; B tap ;;
last_tap:
    # Avoid reading past K; load the clamp row instead.
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR13 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; BEQ LR7 CR0 last_tile ;;
    ACTIVATE.QUANTIZE generic {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR7 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
    DEC LR14 1 ; BEQ LR14 CR0 next_batch ;;
    BEQ LR1 LR9 next_chunk ;;
    B pixel ;;
next_chunk:
    SET LR1 LR12 ; INC LR2 1 ; B pixel ;;
next_batch:
    ADD LR2 LR2 {{ cr.batch_step }} ; DEC LR15 1 ; BNE LR15 CR0 batch ;;
    HALT ;;
{% endif %}
