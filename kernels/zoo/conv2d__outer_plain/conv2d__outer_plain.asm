{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set blocks = (in0_d1 + 127) // 128 %}
{% set act = act_out0 | default('identity') %}
{% set cols = 128 // out0_d2 %}

{% macro bias_pair() %}
    LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR15 ;;
    MULT.RC.VE LR15 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD ;;
{% endmacro %}

{% if kh == 1 and kw == 1 and padding == 0 and blocks == 1 and cols <= 32 and out0_d2 <= 32 and out0_d3 % cols == 0 and (out0_d2 - 1) * stride < in0_d2 and (out0_d3 - 1) * stride < in0_d3 %}
{% set single = in0_d1 <= 64 %}
{% if single %}
{# Keep both bias digits and the tap resident. Issue the input lookahead
   during bias initialization and retire the output with the last dot. #}
    SET LR15 CR0 ; INC LR13 128 ; SET LR10 {{ cr.widths }}.L ;;
    INC LR14 255 ; DEC LR0 1 ;;
    INC LR14 1 ; DEC LR10 {{ cols }} ;;
narrow_channel:
    SET LR3 LR2 ; SET LR7 LR15 ; SET LR5 LR15 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR13 ;;
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.weights }} LR14 ;;
    INC LR3 1 ; LD.MULT R0 LR3 {{ cr.weights }} ;;
narrow_row:
    MULT.RC.VE LR13 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; SET LR8 LR7 ; SET LR9 LR15 ;;
    MULT.RC.VE LR14 CR1 0 LR15 {{ ds }} {{ qi }} ; ACC.ADD ; DEC LR9 1 ;;
{% macro narrow_dot(col, y) %}
    MULT.RC.VV LR15 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} ; INC LR9 1
    {%- if y + 1 < out0_d2 %} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ; ADD LR8 LR8 {{ cr.ystep }} {% if y == 0 %}; INC LR7 {{ stride }} {% endif %}
    {%- elif col + 1 < cols %} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; SET LR8 LR7
    {%- endif %}
    {%- if y + 1 == out0_d2 and col + 1 == cols %} ; INC LR0 1 ; INC LR5 {{ cols }} ; ACTIVATE.QUANTIZE {{ act }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR0 ; BLT.S LR5 LR10 narrow_row {% endif %} ;;
{% endmacro %}
{% for col in range(cols) %}
{% for y in range(out0_d2) %}
    {{ narrow_dot(col, y) }}
{% endfor %}
{% endfor %}
    INC LR1 1 ; INC LR2 4 ;;
    BLT.S LR1 {{ cr.out0_d1 }} narrow_channel ;;
    HALT ;;
{% else %}
{# Keep the tap weights resident for the whole channel. Narrow pointwise
   taps use one weight row; wider taps prefetch on the second dot. #}
    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ;;
point_channel:
    SET LR7 LR15 ; SET LR5 LR15 ; SET LR3 LR2 ;;
    INC LR3 2 ; LD.MULT R0 LR3 {{ cr.weights }} ;;
    INC LR3 1 ; LD.MULT R1 LR3 {{ cr.weights }} ;;
point_row:
    SET LR3 LR2 ;;
    {{ bias_pair() }}
    SET LR9 LR15 ; SET LR8 LR7 ;;
    DEC LR9 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 ;;
{% for col in range(cols) %}
{% for y in range(out0_d2) %}
    MULT.RC.VV LR15 R0 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} ; INC LR9 1 {% if y + 1 < out0_d2 %}; ADD LR8 LR8 {{ cr.ystep }}{% else %}; INC LR7 {{ stride }}{% endif %} ;;
    MULT.RC.VV LR15 R1 0 LR15 {{ ds }} {{ qi }} ; AGG.SUM LR9 {{ ds }} {% if y + 1 < out0_d2 %}; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR15 {% elif col + 1 < cols %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR15 ; SET LR8 LR7 {% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR0 ; INC LR5 {{ cols }} ;;
    INC LR0 1 ; BLT.S LR5 {{ cr.widths }}.L point_row ;;
    INC LR1 1 ; INC LR2 4 ;;
    BLT.S LR1 {{ cr.out0_d1 }} point_channel ;;
    HALT ;;
{% endif %}
{% else %}

{# Keep both digits of a tap resident while streaming the valid input
   heights. Reduce each product directly into its packed output lane. #}
{% macro tap(y, x) %}
{% set tag = y ~ '_' ~ x %}
{% set dy = y - padding %}
{% set dx = x - padding %}
{% set first = (-dy + stride - 1) // stride if dy < 0 else 0 %}
{% set end = [out0_d2, (in0_d2 - dy + stride - 1) // stride] | min %}
{% if end > first %}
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
{% if end - first > 1 %}
{% if end >= 2 %}
    INC LR10 {{ end - 2 }} ;;
{% endif %}
{% endif %}
{% if blocks > 1 %}
block_{{ tag }}:
{% endif %}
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
{% if blocks > 1 %}
    BLT.S LR15 LR11 block_{{ tag }} ;;
{% endif %}
{% if dx < 0 or (out0_d3 - 1) * stride + dx >= in0_d3 %}
    B end_{{ tag }} ;;
skip_{{ tag }}:
    INC LR3 {{ 2 * blocks }} ;;
end_{{ tag }}:
{% endif %}
{% else %}
    INC LR3 {{ 2 * blocks }} ;;
{% endif %}
{% endmacro %}

    SET LR15 CR0 ; SET LR0 CR0 ; SET LR1 CR0 ;;
    SET LR2 CR0 ;;
channel:
    SET LR5 LR15 ; SET LR7 LR15 ;;
row:
    SET LR3 LR2 ; SET LR6 LR15 ;;
    {{ bias_pair() }}
column:
    SET LR3 LR2 ;;
    INC LR3 2 ;;
{% for y in range(kh) %}
{% for x in range(kw) %}
    {{ tap(y, x) }}
{% endfor %}
{% endfor %}
    INC LR5 1 ; INC LR6 {{ out0_d2 }} ; INC LR7 {{ stride * blocks }} ;;
    BGE.S LR5 {{ cr.widths }}.L tail ;;
    BLT.S LR6 {{ cr.packed_lanes }} column ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.outds }}.L {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; B row ;;
tail:
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tailds }}.L {{ qo }} {{ cr.out0 }} LR0 ;;
    INC LR0 1 ; INC LR1 1 ; SET LR2 LR3 ;;
    BLT.S LR1 {{ cr.out0_d1 }} channel ;;
    HALT ;;
{% endif %}
