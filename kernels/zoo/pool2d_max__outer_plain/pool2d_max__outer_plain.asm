{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% set vector_y = k == 7 and padding == 3 and stride == 1 %}
{% macro tap(mode) %}MULT.EE LR6 CR1 0 LR5 {{ full }} {{ q }} ; AGG.MAX{{ mode }} LR10 {{ one }}{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
plane:
    # Horizontal pooling reduces full vectors of Y lanes in place. The
    # intermediate is one horizontally pooled plane, reused across output Y.
    SET LR4 CR0 ; SET LR15 CR0 ; SET LR5 CR0 ;;
    SET LR12 LR13 ;;
{% if padding %}
    DEC LR4 {{ padding }} ;;
{% for _ in range(padding) %}    SUB LR12 LR12 {{ cr.segments }} ;;{% endfor %}
{% endif %}
horizontal_x:
    SET LR7 LR4 ; SET LR8 LR4 ; SET LR10 LR12 ;;
    INC LR8 {{ k }} ;;
    BLT.S LR8 {{ cr.width }} horizontal_left ;;
    SET LR8 {{ cr.width }} ;;
horizontal_left:
{% if padding %}
    BGE.S LR7 CR0 horizontal_column ;;
    SET LR7 CR0 ; SET LR10 LR13 ;;
{% endif %}
horizontal_column:
    SET LR14 CR0 ; DEC LR8 1 ;;
horizontal_segment:
    SET LR6 LR7 ; ADD LR9 LR10 LR14 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    BEQ LR6 LR8 horizontal_single ; SET LR11 LR8 ;;
    # Keep the last tap separate so the pipelined load never crosses the edge.
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.MAX.FIRST ; ADD LR9 LR9 {{ cr.segments }} ; LD.MULT R0 LR9 {{ cr.in0 }} ; DEC LR11 1 ;;
    BEQ LR6 LR11 horizontal_last ; INC LR6 1 ;;
horizontal_tap:
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.MAX ; ADD LR9 LR9 {{ cr.segments }} ; LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR6 1 ; BLT.S LR6 LR11 horizontal_tap ;;
horizontal_last:
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.MAX ; B horizontal_store ;;
horizontal_single:
    MULT.VE LR5 CR1 0 LR5 {{ full }} {{ q }} ; ACC.MAX.FIRST ;;
horizontal_store:
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.horizontal }} LR15 ; INC LR14 1 ;;
    INC LR15 1 ; BNE LR14 {{ cr.segments }} horizontal_segment ;;
    BEQ LR4 {{ cr.xend }} vertical_begin ;;
{% for _ in range(stride - 1) %}    ADD LR12 LR12 {{ cr.segments }} ;;{% endfor %}
    INC LR4 {{ stride }} ; ADD LR12 LR12 {{ cr.segments }} ; B horizontal_x ;;
vertical_begin:
{% if vector_y %}
    # The second half of scratch holds full Y-window maxima. Only interior
    # lanes are consumed; clipped and cross-segment windows use the original.
    SET LR6 LR15 ; SET LR9 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 ; SET LR5 CR0 ; SET LR7 CR0 ;;
vector_vertical:
    LD.MULT.CYCLIC LR9 {{ cr.horizontal }} LR8 ; SET LR11 LR8 ;;
{% for dx in range(-3, 4) %}
    MULT.RC.VE LR11 CR1 0 LR5 {{ full }} {{ q }} ; ACC.MAX{% if loop.first %}.FIRST ; DEC LR11 3{% else %} ; INC LR11 1{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.horizontal }} LR6 ; INC LR9 1 ;;
    INC LR6 1 ; BLT.S LR9 LR15 vector_vertical ;;
{% endif %}
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
row:
    # Clip Y once for the entire output row. Split it at the input lane boundary.
    SET LR7 LR2 ; SET LR3 LR2 ; SET LR14 CR0 ;;
    INC LR3 {{ k }} ; BGE.S LR7 CR0 clip_bottom ;;
    SET LR7 CR0 ;;
clip_bottom:
    BLT.S LR3 {{ cr.height }} locate_segment ;;
    SET LR3 {{ cr.height }} ;;
locate_segment:
{% if in0_d1 > 128 %}
    SET LR5 CR0 ;;
    INC LR5 128 ;;
segment_loop:
    BLT.S LR7 LR5 split_segment ;;
    DEC LR7 128 ; DEC LR3 128 ; INC LR14 1 ; B segment_loop ;;
split_segment:
{% endif %}
    SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% if in0_d1 > 128 %}
    DEC LR3 1 ;;
    BLT.S LR3 LR5 lane_limits ;;
    # LR3 is now the last lane before splitting, not the exclusive end.
    SUB LR11 LR3 LR5 ; SET LR3 LR5 ;;
    DEC LR3 1 ;;
lane_limits:
{% else %}
    DEC LR3 1 ;;
{% endif %}
    # The branch sees the old lane index; MULT sees the incremented one.
    DEC LR3 1 ;;
    SET LR4 CR0 ; SET LR12 LR14 ; SET LR10 CR0 ;;
    SET LR5 CR0 ;;
{% if padding %}
    DEC LR4 {{ padding }} ;;
{% endif %}
{% if k >= 3 %}
    # Most rows have a complete window within one input segment. Dispatch
    # once per row so their hot loop needs neither clipping nor tap branches.
    SUB LR9 LR3 LR7 ; SET LR8 CR0 ;;
    INC LR8 {{ k - 2 }} ;;
    BNE LR9 LR8 pixel ;;
{% if vector_y %}
    ADD LR12 LR12 LR15 ; INC LR7 3 ; SET LR4 CR0 ;;
{% if out0_d2 > 128 %}
    INC LR4 {{ (out0_d2 - 1) // 128 }} ;;
{% endif %}
transpose_chunk:
    SET LR10 CR0 ; SET LR8 CR0 ;;
{% if out0_d2 > 128 %}
    INC LR8 127 ;;
{% if out0_d2 % 128 %}
    BNZ LR4 transpose_load ;;
    DEC LR8 {{ 128 - out0_d2 % 128 }} ;;
{% endif %}
{% elif out0_d2 > 1 %}
    INC LR8 {{ out0_d2 - 1 }} ;;
{% endif %}
transpose_load:
    LD.MULT R0 LR12 {{ cr.horizontal }} ; DEC LR10 1 ;;
    # Pipeline the next load, except for the last column in each chunk.
    # LR10 starts at -1; the branch sees the old index, while AGG sees
    # the incremented destination. Reserve the last column for the drain.
{% if out0_d2 % 128 == 1 %}
    BZ LR8 transpose_last ;;
{% endif %}
    DEC LR8 2 ;;
transpose_column:
    MULT.EE LR7 CR1 0 LR5 {{ full }} {{ q }} ; AGG.SUM.FIRST LR10 {{ one }} ; INC LR10 1 ; ADD LR12 LR12 {{ cr.segments }} ; LD.MULT R0 LR12 {{ cr.horizontal }} ; BLT.S LR10 LR8 transpose_column ;;
transpose_last:
    MULT.EE LR7 CR1 0 LR5 {{ full }} {{ q }} ; AGG.SUM.FIRST LR10 {{ one }} ; INC LR10 1 ; ADD LR12 LR12 {{ cr.segments }} ;;
{% if out0_d2 > 128 %}
    BZ LR4 row_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR0 ; DEC LR4 1 ;;
    INC LR0 1 ; B transpose_chunk ;;
{% else %}
    B row_tail ;;
{% endif %}
{% else %}
    SET LR15 CR0 ; SET LR10 CR0 ;;
{% if out0_d2 > 128 %}
    INC LR15 {{ (out0_d2 - 1) // 128 }} ;;
{% endif %}
    DEC LR10 1 ;;
fast_chunk:
    SET LR8 CR0 ;;
{% if out0_d2 > 128 %}
    INC LR8 127 ;;
{% if out0_d2 % 128 %}
    BNZ LR15 fast_load ;;
    DEC LR8 {{ 128 - out0_d2 % 128 }} ;;
{% endif %}
{% elif out0_d2 > 1 %}
    INC LR8 {{ out0_d2 - 1 }} ;;
{% endif %}
fast_load:
    LD.MULT R0 LR12 {{ cr.horizontal }} ;;
fast_pixel:
    {{ tap('.FIRST') }} ; SET LR6 LR7 ; INC.MODP2 LR10 CR1 7 ;;
{% for _ in range(k - 2) %}
    {{ tap('') }} ; INC LR6 1 {% if loop.last %}; BEQ LR10 LR8 fast_last{% endif %} ;;
{% endfor %}
    {{ tap('') }} ; INC LR6 1 ; ADD LR12 LR12 {{ cr.segments }} ; LD.MULT R0 LR12 {{ cr.horizontal }} ; B fast_pixel ;;
fast_last:
    {{ tap('') }} ; INC LR6 1 ; ADD LR12 LR12 {{ cr.segments }} ;;
{% if out0_d2 > 128 %}
    BZ LR15 row_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR0 ; DEC LR15 1 ;;
    INC LR0 1 ; B fast_chunk ;;
{% else %}
    B row_tail ;;
{% endif %}
{% endif %}
{% endif %}
pixel:
    LD.MULT R0 LR12 {{ cr.horizontal }} ; SET LR6 LR7 ;;
    {{ tap('.FIRST') }} ;;
    BLT.S LR3 LR7 first_done ;;
{% for _ in range(k - 1) %}
    {{ tap('') }} ; INC LR6 1 ; BGE.S LR6 LR3 first_done ;;
{% endfor %}
first_done:
{% if in0_d1 > 128 %}
    BLT.S LR11 CR0 pixel_done ; ADD LR9 LR12 CR1 ;;
    LD.MULT R0 LR9 {{ cr.horizontal }} ;;
    SET LR6 CR0 ; DEC LR11 1 ;;
    DEC LR6 1 ;;
second_segment:
    {{ tap('') }} ; INC LR6 1 ; BLT.S LR6 LR11 second_segment ;;
    INC LR11 1 ;;
{% endif %}
pixel_done:
    BEQ LR4 {{ cr.xend }} row_tail ; INC.MODP2 LR10 CR1 7 ;;
    BNZ LR10 advance_x ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ;;
advance_x:
    INC LR4 {{ stride }} ; ADD LR12 LR12 {{ cr.segments }} ; B pixel ;;
row_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; BEQ LR2 {{ cr.yend }} plane_done ;;
    INC LR2 {{ stride }} ; B row ;;
plane_done:
    BEQ LR1 {{ cr.planes }} done ;;
    INC LR1 1 ; ADD LR13 LR13 {{ cr.plane_rows }} ; B plane ;;
done:
    HALT ;;
