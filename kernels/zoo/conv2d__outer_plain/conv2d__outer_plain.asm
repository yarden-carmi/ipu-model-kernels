{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set blocks = (in0_d1 + 127) // 128 %}
{% set tiled = blocks == 2 and stride == 1 and padding == 1 and kh == 3 and kw == 3 and in0_d2 == out0_d2 and in0_d3 == out0_d3 and 3 <= out0_d2 <= 128 and 3 <= out0_d3 %}
{% set pack = 128 // out0_d2 %}
{# Keep the tap's weight rows resident while streaming two input blocks.
   For single-digit taps, each product also loads that block's next pixel. #}
{% macro dot_pair(final, tag, single) %}
{% if single %}
    MULT.RC.VV LR15 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} ; INC LR9 1 {% if not final %}; ADD LR8 LR8 LR13 ; LD.MULT R0 LR8 {{ cr.in0 }}{% else %}; INC LR4 2{% endif %} ;;
    MULT.RC.VV LR12 R1 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} {% if not final %}; INC LR8 1 ; LD.MULT R1 LR8 {{ cr.in0 }} ; BLT.S LR9 LR10 pair_{{ tag }}{% else %}; INC LR6 {{ out0_d2 }} ; BLT.S LR4 LR5 col_{{ tag }}{% endif %} ;;
{% else %}
    MULT.RC.VV LR15 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} ; INC LR9 1 ; {% if not final %}ADD LR8 LR8 LR13{% endif %} ;;
    MULT.RC.VV LR11 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} {% if not final %}; LD.MULT R0 LR8 {{ cr.in0 }}{% endif %} ;;
    MULT.RC.VV LR12 R1 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} {% if not final %}; INC LR8 1{% else %}; INC LR4 2{% endif %} ;;
    MULT.RC.VV LR14 R1 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} {% if not final %}; LD.MULT R1 LR8 {{ cr.in0 }} ; BLT.S LR9 LR10 pair_{{ tag }}{% else %}; INC LR6 {{ out0_d2 }} ; BLT.S LR4 LR5 col_{{ tag }}{% endif %} ;;
{% endif %}
{% endmacro %}
{% macro paired_tap(y, x, first, end, tag) %}
{% set dx = x - padding %}
{# Match fold(): the top tap row uses one NX8 digit per block. #}
{% set single = y == 0 %}
    LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ; SET LR4 LR7 ; SET LR6 LR15 ;;
    INC LR3 1 {% if not single %}; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR11{% endif %} {% if dx < 0 %}; BNE LR7 LR15 left_{{ tag }}{% endif %} ;;
{% if dx < 0 %}
    INC LR4 2 ; INC LR6 {{ out0_d2 }} ;;
left_{{ tag }}:
{% endif %}
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR12 ;;
{% if not single %}    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR14 ;;{% endif %}
    INC LR3 {{ 2 if single else 1 }} ; BGE.S LR4 LR5 end_{{ tag }} ;;
col_{{ tag }}:
    ADD LR8 LR4 {{ [cr.full, cr.outds, cr.tailds][y] }}.H ; SET LR9 LR6 ; SET LR10 LR6 {% if dx > 0 %}; BGE.S LR4 {{ cr.packed_lanes }}.H end_{{ tag }}{% endif %} ;;
{% if dx != 0 %}
    {{ 'DEC' if dx < 0 else 'INC' }} LR8 2 ;;
{% endif %}
    LD.MULT R0 LR8 {{ cr.in0 }} ; {% if first == 0 %}DEC LR9 1 ;{% endif %} INC LR10 {{ end - 2 }} ;;
    INC LR8 1 ; LD.MULT R1 LR8 {{ cr.in0 }} ;;
pair_{{ tag }}:
    {{ dot_pair(false, tag, single) }}
    {{ dot_pair(true, tag, single) }}
end_{{ tag }}:
{% endmacro %}
{% macro tap(y, x) %}
{% set tag = y ~ '_' ~ x %}
{% set dy = y - padding %}
{% set dx = x - padding %}
{% set first = (-dy + stride - 1) // stride if dy < 0 else 0 %}
{% set end = [out0_d2, (in0_d2 - dy + stride - 1) // stride] | min %}
{% if end > first %}
{% if tiled %}
    {{ paired_tap(y, x, first, end, tag) }}
{% else %}
    SET LR8 LR7 ; SET LR11 LR15 ; SET LR10 LR6 ;;
{% if dx < 0 %}
    DEC LR8 {{ blocks }} ;;
    BLT.S LR8 LR15 skip_{{ tag }} ;;
{% elif dx > 0 %}
    INC LR8 {{ dx * blocks }} ;;
{% endif %}
{% if (out0_d3 - 1) * stride + dx >= in0_d3 %}
    BGE.S LR8 {{ cr.widths }}.H skip_{{ tag }} ;;
{% endif %}
    ADD LR12 LR8 {{ [cr.full, cr.outds, cr.tailds][y] }}.H ; INC LR11 {{ blocks }} ;;
{% if end - first > 1 and end >= 2 %}
    INC LR10 {{ end - 2 }} ;;
{% endif %}
{% if blocks > 1 %}block_{{ tag }}:{% endif %}
    LD.MULT R0 LR3 {{ cr.weights }} ; SET LR9 LR6 ; SET LR8 LR12 ;;
    INC LR3 1 ; LD.MULT R1 LR3 {{ cr.weights }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ; INC LR3 1 ; {{ 'INC LR9 ' ~ (first - 1) if first > 1 else ('DEC LR9 1' if first == 0 else 'INC LR9 0') }} ;;
{% if end - first > 1 %}
height_{{ tag }}:
    MULT.RC.VV LR15 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} ; INC LR9 1 ; ADD LR8 LR8 {{ cr.ystep }} ;;
    MULT.RC.VV LR15 R1 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ; BLT.S LR9 LR10 height_{{ tag }} ;;
{% endif %}
    MULT.RC.VV LR15 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} ; INC LR9 1 ;;
    MULT.RC.VV LR15 R1 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} {% if blocks > 1 %}; INC LR12 1 ; DEC LR11 1{% endif %} ;;
{% if blocks > 1 %}    BLT.S LR15 LR11 block_{{ tag }} ;;{% endif %}
{% if dx < 0 or (out0_d3 - 1) * stride + dx >= in0_d3 %}
    B end_{{ tag }} ;;
skip_{{ tag }}:
    INC LR3 {{ 2 * blocks }} ;;
end_{{ tag }}:
{% endif %}
{% endif %}
{% else %}    INC LR3 {{ 2 * blocks }} ;;{% endif %}
{% endmacro %}
    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ;;
{% if tiled %}
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    INC LR11 128 ; INC LR12 255 ; INC LR14 192 ;;
    INC LR12 1 ; INC LR14 192 ; SET LR13 {{ cr.ystep }} ;;
    DEC LR13 1 ;;
channel:
    SET LR7 LR15 ;;
tile:
    LD.MULT.CYCLIC LR2 {{ cr.weights }} LR15 ; SET LR3 LR2 ; SET LR5 LR7 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ; INC LR5 {{ 2 * pack }} ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD ; INC LR3 1 ; BLT.S LR5 {{ cr.widths }}.H tiled_taps ;;
    SET LR5 {{ cr.widths }}.H ;;
tiled_taps:
{% for y in range(kh) %}{% for x in range(kw) %}{{ tap(y, x) }}{% endfor %}{% endfor %}
    BGE.S LR5 {{ cr.widths }}.H tiled_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; SET LR7 LR5 ; B tile ;;
tiled_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailds }}.L {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR1 1 ; SET LR2 LR3 ;;
    BLT.S LR1 {{ cr.out0_d1 }} channel ;;
    HALT ;;
{% else %}
channel:
    SET LR5 LR15 ; SET LR7 LR15 ;;
row:
    SET LR3 LR2 ; SET LR6 LR15 ;;
    LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD ;;
column:
    SET LR3 LR2 ;;
    INC LR3 2 ;;
{% for y in range(kh) %}{% for x in range(kw) %}{{ tap(y, x) }}{% endfor %}{% endfor %}
    INC LR5 1 ; INC LR6 {{ out0_d2 }} ; INC LR7 {{ stride * blocks }} ;;
    BGE.S LR5 {{ cr.widths }}.L tail ;;
    BLT.S LR6 {{ cr.packed_lanes }}.L column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; B row ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailds }}.L {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR1 1 ; SET LR2 LR3 ;;
    BLT.S LR1 {{ cr.out0_d1 }} channel ;;
    HALT ;;
{% endif %}
