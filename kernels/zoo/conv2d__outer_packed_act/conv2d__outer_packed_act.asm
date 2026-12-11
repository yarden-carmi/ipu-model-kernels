{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pack = [1, 128 // in0_d2] | max %}
{% set ob = (out0_d1 + 127) // 128 %}
{% if cin == groups and cin == cout and cin <= 128 and 65 <= in0_d2 <= 128 and in0_d2 % 2 == 0 and in0_d3 % 2 == 0 and kh == 3 and kw == 3 and padding == 1 and stride == 2 %}
{# LR2 is the vertical window start, LR3 its top padding mask, and
   LR12 the coefficient phase offset. Each reduction lands in channel LR6. #}
{% macro dot(next=true, tag='', first=false, left=false) %}
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
    MULT.RC.VV LR2 R0 0 LR3 {{ full }} {{ qi }} ; AGG.SUM LR6 {{ cr.full }}.H ; LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
    MULT.RC.VV LR2 R0 0 LR3 {{ full }} {{ qi }} ; AGG.SUM LR15 {{ cr.full }}.H {% if next %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; INC LR7 1 {% else %}; INC LR9 18 ; ADD LR8 LR8 {{ cr.stepc }} ; INC LR6 1 ; BLT.S LR6 {{ cr.channels }}.L dw_channel_{{ tag }} {% endif %} ;;
{% endmacro %}
{% macro pixel(tag, left=false) %}
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR8 LR4 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 {% if not left %}; DEC LR8 1{% endif %} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ADD LR9 LR12 CR1 ;;
{% if left %}    INC LR9 2 ;;{% endif %}
dw_channel_{{ tag }}:
    SET LR5 LR9 ; SET LR7 LR8 ; SET LR15 LR6 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
{% if not left %}
    {{ dot(first=true) }}
    {{ dot() }}
{% else %}
    {{ dot(first=true, left=true) }}
{% endif %}
    {{ dot(false, tag) }}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR4 2 {% if not left %}; BLT.S LR4 {{ cr.output_ends }}.L dw_x{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR1 ; SET LR11 CR0 ;;
    INC LR3 2 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
dw_y:
    SET LR10 CR0 ; SET LR12 CR0 ;;
{% for phase in range(7) %}
    BEQ LR13 LR10 dw_phase_{{ phase }} ; INC LR10 1 ;;
{% endfor %}
{% for phase in [7, 0, 1, 2, 3, 4, 5, 6] %}
dw_phase_{{ phase }}:
    SET LR2 LR11 ; {% if phase // 3 %}INC LR12 {{ 6 * (phase // 3) }} ; {% endif %} ;;
    {{ 'INC' if phase % 3 == 2 else 'DEC' }} LR2 {{ 1 if phase % 3 else 3 }} ; B dw_row ;;
{% endfor %}
dw_row:
    INC.MODP2 LR2 CR0 9 ;;
    SET LR4 CR0 ;;
    {{ pixel('left', true) }}
dw_x:
    {{ pixel('interior') }}
    SET LR3 CR0 ; INC.MODP2 LR13 CR1 3 ; INC LR14 2 ;;
    BGE.S LR14 {{ cr.bounds }}.L dw_end ;;
    BNE LR13 CR0 dw_y ;;
    INC LR11 16 ; B dw_y ;;
dw_end:
    HALT ;;
{% else %}
{# Valid unit-stride windows never leave the input. Track their packed
   row and lane directly rather than dividing the x coordinate per tap. #}
{% set rolling = pack > 1 and padding == 0 and stride == 1 %}
{% set single_row = cin == 3 and kh == 7 and pack == 1 and 128 < in0_d2 <= 256 %}
{% set packed_digits = single_row and kw == 7 and stride == 2 and cout <= 64 and out0_d3 % 2 == 0 %}
{% set fast32 = cin == 32 and cout == 32 and in0_d3 == 322 and in0_d2 == 32 and kh == 3 and kw == 3 and padding == 0 %}
{% set compact = cout <= 64 and kh == kw == 3 and in0_d2 <= 128 %}
{% set fast32 = fast32 and not compact %}
{% set digits = 1 if compact else 2 %}

{% macro advance_packed(tag, row, lane) %}
{% if not fast32 %}    INC {{ lane }} {{ in0_d2 }} ;;
{% endif %}
    BLT.S {{ lane }} {{ cr.interior_end }}.H phase_{{ tag }} ;;
    SET {{ lane }} CR0 ; INC {{ row }} 1 ;;
phase_{{ tag }}:
{% endmacro %}

{# Stream one output-channel vector of weights per word. Each R0 load
   supplies all the vertical samples for one input channel and x tap. #}
{% macro vertical(tag, first, end) %}
{% if cin == 3 and kh == 7 and in0_d2 > 128 and tag.endswith('_interior') %}
    {% for ci in range(3) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ; ADD LR13 LR9 CR1 ;;
    LD.MULT R1 LR13 {{ cr.in0 }} ;;
    {% for ky in range(7) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if ci == 2 and loop.last %}; INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.ends }}.H x_tap_{{ tag.replace('_interior', '') }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% elif cin == 3 and kh == 7 and padding == 0 and in0_d2 <= 128 %}
    ADD LR14 LR6 LR2 ; SET LR9 LR4 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {% for ci in range(3) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
    {% for ky in range(first, end) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {% endfor %}
    {% endfor %}
{% else %}
{% if not (cin == 3 and kh == 7 and in0_d2 > 128 and tag.endswith('_interior')) %}
    ADD LR14 LR6 LR2 ; SET LR9 LR4 ; SET LR12 CR0 ;;
{% if first %}
    INC LR14 {{ first }} ; INC LR5 {{ digits * first }} ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% endif %}
ci_{{tag}}:
{% if not compact and ((cin == 64 and cout == 64 and in0_d3 == 162) or (cin == 32 and cout == 32 and in0_d3 == 322)) and kh == 3 and kw == 3 and padding == 0 %}
{% set nc = 32 if cin == 32 else 2 %}
{% for c in range(nc) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
    {% for ky in range(first, end) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 1 if c == nc - 1 and cin != 32 else 2 }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} {% if fast32 and c == nc - 1 and loop.last %}; INC LR6 32{% elif (c != nc - 1 or cin == 32) and loop.last %}; INC LR12 1{% if c == nc - 1 %} ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %}{% endif %} ;;
    {% if c == nc - 1 and cin != 32 %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %} ;;
    {% endif %}
    {% endfor %}
{% endfor %}
{% else %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
{% if in0_d2 > 128 %}
    ADD LR13 LR9 CR1 ; LD.MULT R1 LR13 {{ cr.in0 }} ;;
{% endif %}
{% for ky in range(first, end) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 1 + (kh - end + first if compact and loop.last else 0) }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} {% if compact and loop.last %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %} ;;
{% if not compact %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 1 if not loop.last else 1 + 2 * (kh - end + first) }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %} ;;
{% endif %}
{% endfor %}
{% endif %}
{% if first %}
    DEC LR5 {{ digits * first }} ;;
{% endif %}
{% endif %}
{% endmacro %}

{% macro generic_vertical(tag) %}
    SET LR9 LR4 ; SET LR12 CR0 ;;
{% if single_row and ob == 1 %}
    {# Clip the vertical interval before the channel loop. The scalar
       index spans R0:R1, so a window crossing lane 127 needs no split. #}
    SET LR13 LR2 ; SET LR15 LR2 ;;
    INC LR15 {{ kh - 1 }} ; BGE.S LR13 CR0 clipped_top_{{tag}} ;;
    SET LR13 CR0 ;;
clipped_top_{{tag}}:
    BLT.S LR15 {{ cr.bounds }}.L clipped_bottom_{{tag}} ;;
    SET LR15 {{ cr.bounds }}.L ;;
    DEC LR15 1 ;;
clipped_bottom_{{tag}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR14 LR9 CR1 ; SUB LR11 LR13 CR1 ; SUB LR6 LR13 LR2 ;;
    LD.MULT R1 LR14 {{ cr.in0 }} ; ADD LR9 LR9 {{ cr.stepc }} ; ADD LR6 LR6 LR6 ;;
    SET LR14 LR5 ; ADD LR5 LR5 LR6 ;;
    INC LR14 {{ 2 * kh }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
clipped_ky_{{tag}}:
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; INC LR11 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; BLT.S LR11 LR15 clipped_ky_{{tag}} ;;
    SET LR5 LR14 ; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L clipped_bottom_{{tag}} ;;
{% else %}
generic_ci_{{tag}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR13 LR2 ; ADD LR11 LR6 LR2 ;;
{% if in0_d2 > 128 %}
    ADD LR14 LR9 CR1 ; LD.MULT R1 LR14 {{ cr.in0 }} ;;
{% endif %}
    ADD LR9 LR9 {{ cr.stepc }} ;;
{% for ky in range(kh) %}
    BLT.S LR13 CR0 omit_{{tag}}_{{ky}} ;;
    BGE.S LR13 {{ cr.bounds }}.L omit_{{tag}}_{{ky}} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% if not compact %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% endif %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; B next_y_{{tag}}_{{ky}} ;;
 omit_{{tag}}_{{ky}}:
{% if not compact %}    INC LR5 1 ;;{% endif %}
next_y_{{tag}}_{{ky}}:
    INC LR5 1 {% if not loop.last %}; INC LR13 1 ; INC LR11 1{% else %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L generic_ci_{{tag}}{% endif %} ;;
{% endfor %}
{% endif %}
{% endmacro %}

{% if single_row %}
{# A whole vertical window fits in one physical row. Clip the horizontal
   tap interval once per pixel, then advance the row and coefficient streams
   together. LR15 is the height chunk, LR14 the lane within it. #}
{% macro single_row_pixels() %}
{% if packed_digits %}
    {# The packed bias and taps start after 296 split-digit rows.
       R1 holds the inverse residual scale from the row after that stream. #}
    SET LR4 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR4 255 ; INC LR12 128 ; SET LR5 CR0 ;;
    INC LR4 41 ; INC LR5 255 ; INC LR13 64 ;;
    INC LR5 189 ; LD.MULT R1 LR5 {{ cr.weights }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.weights }} LR0 ;;
    SET LR5 LR4 ;;
{% else %}
    SET LR5 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% endif %}
single_x:
{% if packed_digits %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR7 LR3 LR3 ; INC LR5 1 ;;
    ADD LR7 LR7 LR15 ; ADD LR8 LR7 LR10 ;;
{% else %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; ADD LR7 LR3 LR3 ; INC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ADD LR7 LR7 LR15 ; INC LR5 1 ;;
    ADD LR8 LR7 LR10 ;;
{% endif %}
    BLT.S LR8 LR6 single_clip_left ;;
    SET LR8 LR6 ;;
single_clip_left:
    BGE.S LR7 LR15 single_start ;;
    INC LR7 2 ; INC LR5 {{ (3 if packed_digits else 6) * kh }} ; B single_clip_left ;;
single_start:
    BLT.S LR8 LR7 single_store ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
single_tap:
    {% for ci in range(3) %}
    LD.MULT R0 {{ 'LR7' if ci == 0 else 'LR9' }} {{ cr.in0 }} ; SET LR11 LR14 {% if ci == 0 %}; ADD LR9 LR7 {{ cr.stepc }}{% endif %} ;;
    {% for ky in range(kh) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if not loop.first %}; INC LR11 1{% elif ci == 1 %}; ADD LR9 LR9 {{ cr.stepc }}{% endif %} {% if packed_digits and ci == 2 and loop.last %}; INC LR7 2 ; BLT.S LR7 LR8 single_tap{% endif %} ;;
    {% if not packed_digits %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if ci == 2 and loop.last %}; INC LR7 2 ; BLT.S LR7 LR8 single_tap{% endif %} ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
single_store:
{% if packed_digits %}
    # Keep the leading sum in FP32; only the scaled residual is reloaded.
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.residual_tmp }} LR0 ; SET LR5 LR4 ;;
    LD.MULT.CYCLIC LR0 {{ cr.residual_tmp }} LR0 ;;
    MULT.RC.VE LR13 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 2 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR0 ; BLT.S LR3 {{ cr.output_ends }}.L single_x ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR5 CR0 ; INC LR1 1 ; INC LR3 {{ stride }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; BLT.S LR3 {{ cr.output_ends }}.L single_x ;;
{% endif %}
    B next_output_y ;;
{% endmacro %}
{% endif %}

{% if packed_digits %}
{# The fast path uses one height chunk. On the boundary path, keep both
   chunks in R0:R1 and clip the scalar index once for the entire output row. #}
{% macro packed_edge() %}
    SET LR4 CR0 ; SET LR13 CR0 ; SET LR12 CR0 ;;
    INC LR4 255 ; INC LR13 64 ; INC LR12 128 ;;
    INC LR4 41 ; SET LR14 LR2 ; SET LR15 LR2 ;;
    INC LR15 6 ; BGE.S LR14 CR0 packed_top ;;
    SET LR14 CR0 ;;
packed_top:
    BLT.S LR15 {{ cr.bounds }}.L packed_bottom ;;
    SET LR15 {{ cr.bounds }}.L ;;
    DEC LR15 1 ;;
packed_bottom:
    SUB LR10 LR14 LR2 ; SET LR6 {{ cr.bounds }}.H ;;
    ADD LR6 LR6 LR6 ; SET LR5 LR4 ; DEC LR15 1 ;;
    DEC LR6 2 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
packed_edge_x:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ADD LR7 LR3 LR3 ; INC LR5 1 ;;
    SET LR8 LR7 ;;
    INC LR8 12 ;;
    BLT.S LR8 LR6 packed_edge_left ;;
    SET LR8 LR6 ;;
packed_edge_left:
    BGE.S LR7 CR0 packed_edge_tap ;;
    INC LR7 2 ; INC LR5 21 ; B packed_edge_left ;;
packed_edge_tap:
    SET LR9 LR7 ;;
{% for ci in range(3) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR11 LR9 CR1 ; ADD LR5 LR5 LR10 ;;
    LD.MULT R1 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR11 LR14 {% if ci < 2 %}; ADD LR9 LR9 {{ cr.stepc }}{% endif %} ;;
    DEC LR11 1 ;;
packed_edge_ky_{{ ci }}:
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; INC LR5 1 ; INC LR11 1 ; BLT.S LR11 LR15 packed_edge_ky_{{ ci }} ;;
    SUB LR11 LR15 LR2 ;;
    SUB LR5 LR5 LR11 ;;
    INC LR5 5 ;;
{% endfor %}
    INC LR7 2 ; BLT.S LR7 LR8 packed_edge_tap ;;
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.residual_tmp }} LR0 ; SET LR5 LR4 ; SET LR9 CR0 ;;
    INC LR9 255 ; LD.MULT.CYCLIC LR0 {{ cr.residual_tmp }} LR0 ;;
    INC LR9 189 ; LD.MULT R1 LR9 {{ cr.weights }} ;;
    MULT.RC.VE LR13 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 2 ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR0 ; BLT.S LR3 {{ cr.output_ends }}.L packed_edge_x ;;
    B next_output_y ;;
{% endmacro %}
{% endif %}

{% macro block(b) %}
{% if compact %}    INC LR5 1 ;;{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% if not compact %}    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;{% endif %}
{% if rolling %}
    SET LR4 LR10 ; SET LR6 LR15 ;;
{% endif %}
{% if false %}
    SET LR4 CR0 ; SET LR15 LR3 ;;
fast_split_{{b}}:
    BLT.S LR15 LR10 fast_slot_{{b}} ;;
    SUB LR15 LR15 LR10 ; INC LR4 1 ; B fast_split_{{b}} ;;
fast_slot_{{b}}:
    SET LR6 CR0 ;;
    {% for i in range(19) %}
    BEQ LR15 CR0 fast_start_{{b}} ;;
    INC LR6 6 ; DEC LR15 1 ;;
    {% endfor %}
    B x_tap_{{b}} ;;
fast_start_{{b}}:
    ADD LR14 LR6 LR2 ; SET LR9 LR4 ; SET LR12 CR0 ;;
    {% for i in range(3) %}INC LR9 210 ;;{% endfor %}
    SET LR5 CR0 ;;
    {% for i in range(4) %}INC LR5 255 ;;{% endfor %}
    INC LR5 137 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
fast_ci_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
    {% for x in range(3) %}
    {% for y in range(3) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if x == 0 and y == 0 %}; SUB LR9 LR9 {{ cr.stepc }}{% elif y > 0 %}; INC LR11 1{% else %}; INC LR11 4{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if x == 2 and y == 2 %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L fast_ci_{{b}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    B store_{{b}} ;;
{% endif %}
x_tap_{{b}}:
{% if rolling %}
{% elif pack == 1 %}
    BLT.S LR7 CR0 omit_x_{{b}} ; SET LR6 CR0 ; {{ 'ADD LR4 LR7 LR7' if in0_d2 > 128 else 'SET LR4 LR7' }} ;;
    BGE.S LR7 {{ cr.bounds }}.H omit_x_{{b}} ;;
{% else %}
    BLT.S LR7 CR0 omit_x_{{b}} ;;
    BGE.S LR7 {{ cr.bounds }}.H omit_x_{{b}} ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR15 LR7 ;;
{% if pack == 4 and in0_d3 == 322 %}
{% for n in [64, 32, 16, 8, 4, 2, 1] %}
    SET LR13 CR0 ;;
    INC LR13 {{ 4 * n if n < 64 else 128 }} ;;
{% if n == 64 %}
    ADD LR13 LR13 LR13 ;;
{% endif %}
    BLT.S LR15 LR13 split_skip_{{b}}_{{n}} ;;
    SUB LR15 LR15 LR13 ; INC LR4 {{n}} ;;
split_skip_{{b}}_{{n}}:
{% endfor %}
{% else %}
split_{{b}}:
    BLT.S LR15 LR10 slot_{{b}} ;;
    SUB LR15 LR15 LR10 ; INC LR4 1 ; B split_{{b}} ;;
slot_{{b}}:
{% endif %}
{% if pack > 32 %}
    SET LR6 CR0 ;;
lane_{{b}}:
{% endif %}
{% for i in range(pack-1 if pack <= 32 else 1) %}
    BEQ LR15 CR0 vertical_{{b}} ;;
    INC LR6 {{ in0_d2 }} ; DEC LR15 1 {% if pack > 32 %}; B lane_{{b}}{% endif %} ;;
{% endfor %}
vertical_{{b}}:
{% endif %}
{% if padding == 0 and in0_d2 <= 128 %}
    {{ vertical(b ~ '_valid', 0, kh) }}
{% elif kh == 7 and in0_d2 > 128 %}
{% if cin == 3 %}
    BNE LR10 CR0 edge_{{b}} ; ADD LR14 LR6 LR2 ; SET LR9 LR4 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% else %}
    BLT.S LR2 CR0 edge_{{b}} ;;
    BGE.S LR2 {{ cr.interior_end }}.L edge_{{b}} ;;
{% endif %}
    {{ vertical(b ~ '_interior', 0, kh) }}
{% if cin == 3 %}
    B store_{{b}} ;;
{% else %}
    B next_x_{{b}} ;;
{% endif %}
edge_{{b}}:
    {{ generic_vertical(b) }}
{% elif kh == 3 and padding == 1 and in0_d2 >= 2 and in0_d2 <= 128 %}
    BLT.S LR2 CR0 top_{{b}} ;;
    BGE.S LR2 {{ cr.ends }}.L bottom_{{b}} ;;
    {{ vertical(b ~ '_mid', 0, 3) }}
    B next_x_{{b}} ;;
top_{{b}}:
    {{ vertical(b ~ '_top', 1, 3) }}
    B next_x_{{b}} ;;
bottom_{{b}}:
    {{ vertical(b ~ '_bottom', 0, 2) }}
{% else %}
    {{ generic_vertical(b) }}
{% endif %}
    B next_x_{{b}} ;;
 omit_x_{{b}}:
    ADD LR5 LR5 {{ cr.channels }}.H ;;
next_x_{{b}}:
{% if rolling %}
    {{ advance_packed('tap_' ~ b, 'LR4', 'LR6') }}
{% endif %}
    INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.ends }}.H x_tap_{{b}} ;;
 store_{{b}}:
{% if compact %}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.residual_tmp }} LR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    INC LR11 64 ; INC LR12 128 ; LD.MULT.CYCLIC LR0 {{ cr.residual_tmp }} LR0 ;;
    MULT.RC.VE LR11 LR12 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if fast32 %}; INC LR15 32{% endif %} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
{% if compact %}    LD.MULT R1 LR0 {{ cr.weights }} ;;{% endif %}
    SET LR10 CR0 ; DEC LR1 1 ;;
    INC LR10 {{ pack }} ;;
{% if padding %}
    DEC LR2 {{ padding }} ;;
{% endif %}
output_y:
{% if rolling %}
    SET LR10 CR0 ; SET LR15 CR0 ;;
{% endif %}
{% if cin == 3 and kh == 7 and in0_d2 > 128 %}
    SET LR10 CR1 ; BLT.S LR2 CR0 y_edge ;;
    BGE.S LR2 {{ cr.interior_end }}.L y_edge ;;
    SET LR10 CR0 ;;
y_edge:
{% endif %}
    SET LR3 CR0 ;;
{% if padding %}
    DEC LR3 {{ padding }} ;;
{% endif %}
{% if single_row and ob == 1 %}
    BNE LR10 CR0 {{ 'packed_edge_y' if packed_digits else 'output_x' }} ; SET LR14 LR2 ; SET LR15 CR0 ;;
    BLT.S LR2 {{ cr.interior_end }}.H single_y ;;
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    BLT.S LR2 LR13 {{ 'packed_edge_y' if packed_digits else 'output_x' }} ;;
    DEC LR14 128 ; SET LR15 CR1 ;;
single_y:
    SET LR6 {{ cr.bounds }}.H ;;
    ADD LR6 LR6 LR6 ;;
    DEC LR6 2 ;;
    ADD LR6 LR6 LR15 ; SET LR10 CR0 ; B single_row_start ;;
{% endif %}
{% if not packed_digits %}
output_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    {{ block(b) }}
{% endfor %}
{% if rolling %}
    {{ advance_packed('output', 'LR10', 'LR15') }}
{% endif %}
    INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.output_ends }}.L output_x ;;
{% endif %}
next_output_y:
    INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.output_ends }}.H output_y ;;
    HALT ;;
{% if single_row and ob == 1 %}
single_row_start:
    INC LR10 {{ 2 * (kw - 1) }} ;;
    {{ single_row_pixels() }}
{% endif %}
{% if packed_digits %}
packed_edge_y:
    {{ packed_edge() }}
{% endif %}
{% endif %}
