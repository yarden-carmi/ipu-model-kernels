{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set full = cr.mask ~ '.L' %}
{% set one = cr.mask ~ '.H' %}
{% set vector_y = stride == 1 and k == 2 * padding + 1 and 1 <= padding <= 3 and 128 + padding < in0_d1 <= 256 %}
{% macro tap(mode) %}MULT.EE LR6 CR1 0 LR5 {{ full }} {{ q }} ; AGG.MAX{{ mode }} LR10 {{ one }}{% endmacro %}
{% macro vertical_vector(segment) %}
    SET LR6 LR{{ 7 + segment }} ; SET LR10 CR0 ;;
    DEC LR6 {{ padding + 1 }} {% if segment == 1 %}; INC LR10 {{ padding + 1 }}{% endif %} ;;
{% for d in range(-padding, padding + 1) %}
    MULT.RC.VE LR6 CR1 0 LR10 {{ full }} {{ q }} ; ACC.MAX{% if loop.first %}.FIRST{% endif %} ; INC LR6 1 {% if (segment == 0 and d > 0) or (segment == 1 and d <= 0) %}; DEC LR10 1{% endif %} ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {% if segment == 0 %}{{ full }}{% else %}{{ cr.tail }}.H{% endif %} {{ q }} {{ cr.horizontal }} LR9 ; INC LR9 1 ;;
{% endmacro %}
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
    # Pool Y along the input lanes before moving the result to the output lanes.
    # Keep the horizontal rows for edge and segment-crossing windows. Mixing
    # segments before the scratch store can lose small values to its row scale.
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR7 128 ; INC LR8 128 ; SET LR9 {{ cr.plane_rows }} ;;
    INC LR8 128 ; DEC LR9 1 ; INC LR11 128 ;;
    INC LR11 128 ; SET LR12 {{ cr.plane_rows }} ;;
    INC LR11 128 ; DEC LR12 1 ;;
vertical_x:
    LD.MULT.CYCLIC LR14 {{ cr.horizontal }} LR5 ;;
    LD.MULT.CYCLIC LR14 {{ cr.horizontal }} LR7 ;;
    INC LR14 1 ; LD.MULT.CYCLIC LR14 {{ cr.horizontal }} LR8 ;;
    LD.MULT.CYCLIC LR14 {{ cr.horizontal }} LR11 ;;
    {{ vertical_vector(0) }}
    {{ vertical_vector(1) }}
    BLT.S LR14 LR12 vertical_x ; INC LR14 1 ;;
{% endif %}
    SET LR2 CR0 ;;
{% if padding %}    DEC LR2 {{ padding }} ;;{% endif %}
row:
{% if vector_y %}
    BLT.S LR2 CR0 scalar_row ;;
    SET LR3 {{ cr.yend }} ; SET LR7 LR2 ; SET LR12 {{ cr.plane_rows }} ;;
    INC LR7 {{ padding }} {% if padding > 1 %}; DEC LR3 {{ padding - 1 }}{% endif %} ;;
    BGE.S LR2 LR3 scalar_row ;;
    SET LR5 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
    SET LR11 LR15 ; SET LR14 LR15 ;;
    DEC LR11 {{ padding }} ; INC LR14 {{ padding }} ;;
    BLT.S LR7 LR11 transpose_begin ;;
    BLT.S LR7 LR14 scalar_row ;;
    DEC LR7 128 ; INC LR12 1 ;;
transpose_begin:
    SET LR4 CR0 ;;
transpose_chunk:
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR3 {{ cr.width }} ;;
    INC LR8 128 ; DEC LR10 1 ; SUB LR3 LR3 LR4 ;;
    BGE.S LR3 LR8 transpose_bound ;;
    SET LR8 LR3 ;;
transpose_bound:
    DEC LR8 2 ; LD.MULT R0 LR12 {{ cr.horizontal }} ;;
    BLT.S LR8 CR0 transpose_last ; DEC LR8 1 ;;
transpose_pixel:
    MULT.EE LR7 CR1 0 LR5 {{ full }} {{ q }} ; AGG.MAX.FIRST LR10 {{ one }} ; INC LR10 1 ; ADD LR12 LR12 {{ cr.segments }} ; INC LR4 1 ; LD.MULT R0 LR12 {{ cr.horizontal }} ; BLT.S LR10 LR8 transpose_pixel ;;
transpose_last:
    MULT.EE LR7 CR1 0 LR5 {{ full }} {{ q }} ; AGG.MAX.FIRST LR10 {{ one }} ; INC LR10 1 ; ADD LR12 LR12 {{ cr.segments }} ; INC LR4 1 ;;
    BEQ LR4 {{ cr.width }} row_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; B transpose_chunk ;;
scalar_row:
{% endif %}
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
    # Keep the second segment's branch bound in its pre-increment form.
    # A negative bound below -1 denotes an empty second segment.
    DEC LR11 1 ;;
{% else %}
    DEC LR3 1 ;;
{% endif %}
    # The branch sees the old lane index; MULT sees the incremented one.
    DEC LR3 1 ;;
    SET LR4 CR0 ; SET LR12 LR14 ; SET LR10 CR0 ;;
{% if in0_d1 > 128 %}
    ADD LR14 LR11 CR1 ;;
{% endif %}
    SET LR5 CR0 ;;
{% if padding %}
    DEC LR4 {{ padding }} ;;
{% endif %}
{% if k >= 3 and not vector_y %}
    # Most rows have a complete window within one input segment. Dispatch
    # once per row so their hot loop needs neither clipping nor tap branches.
    SUB LR9 LR3 LR7 ; SET LR8 CR0 ;;
    INC LR8 {{ k - 2 }} ;;
    BNE LR9 LR8 pixel ;;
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
pixel:
    LD.MULT R0 LR12 {{ cr.horizontal }} ; SET LR6 LR7 ;;
    {{ tap('.FIRST') }} ;;
    BLT.S LR3 LR7 first_done ;;
{% for _ in range(k - 1) %}
    {{ tap('') }} ; INC LR6 1 ; BGE.S LR6 LR3 first_done ;;
{% endfor %}
first_done:
{% if in0_d1 > 128 %}
    BLT.S LR14 CR0 pixel_done ; ADD LR9 LR12 CR1 ;;
    SET LR6 CR0 ; LD.MULT R0 LR9 {{ cr.horizontal }} ;;
    {{ tap('') }} ; BLT.S LR11 CR0 pixel_done ;;
{% for _ in range(k - 2) %}
    {{ tap('') }} ; INC LR6 1 {% if not loop.last %}; BGE.S LR6 LR11 pixel_done {% endif %} ;;
{% endfor %}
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
