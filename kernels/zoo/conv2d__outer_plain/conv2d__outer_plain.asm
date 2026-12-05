{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set dot = cr.full ~ '.H' %}
{% set chunks = (in0_d1 + 127) // 128 %}
{% set pack = [8, 128 // out0_d3] | min %}
{% set whole_tiles = out0_d2 % pack == 0 and out0_d3 <= 64 %}

{# One tap and channel chunk at a time. The weight stays resident while
   input rows stream directly into R0 and reduce to packed spatial lanes. #}
{% macro mac(load=false, control='') %}
MULT.RC.VV LR0 R0 0 LR0 {{dot}} {{qi}} ; AGG.SUM LR9 {{dot}} ; INC LR9 1
{% if load %}; LD.MULT R0 LR8 {{cr.in0}} ; ADD LR8 LR8 {{cr.steps}}.L{% endif %}
{{control}} ;;
{% endmacro %}

{% macro tap(dy, dx) %}
{% set tag = (dy+1) ~ '_' ~ (dx+1) %}
{% set left = 1 if dx < 0 else 0 %}
{% set right = [out0_d3, (in0_d3 - 1 - dx) // stride + 1] | min %}
{% set width = right - left %}
{% set start = (left*stride + dx)*chunks*in0_d3 %}
{% set bound = cr.bounds ~ ('.H' if dy == -1 else '.L') %}
SET LR15 CR0 ; LD.MULT.CYCLIC LR4 {{cr.weights}} LR0 ; INC LR4 1 ;;
chunk_{{tag}}:
ADD LR6 LR2 LR15 ; SET LR14 LR1 ; SET LR12 CR0 ;;
{% if dy == -1 %}
SUB LR6 LR6 {{cr.pitch}} ; DEC LR14 1 ; INC LR12 {{pack}} ;;
{% elif dy == 1 %}
ADD LR6 LR6 {{cr.pitch}} ; INC LR14 1 ; INC LR12 {{pack}} ;;
{% else %}
INC LR12 {{pack}} ;;
{% endif %}
{% if left %}SET LR7 CR0 ;;{% else %}SUB LR7 LR0 CR1 ;;{% endif %}
{% if whole_tiles and pack > 1 and out0_d3 > width %}
DEC LR7 {{out0_d3-width}} ;;
{% endif %}
{% if start %}INC LR6 {{start}} ;;{% endif %}
{% if whole_tiles %}
{# Clip the vertical range once per chunk, not inside the row stream. #}
{% if dy == -1 %}
BNE LR13 CR0 row_{{tag}} ;;
ADD LR6 LR6 {{cr.steps}}.H ; INC LR7 {{out0_d3}} ; DEC LR12 1 ;;
{% elif dy == 1 and stride == 1 %}
BNE LR13 {{cr.last}} row_{{tag}} ;;
DEC LR12 1 ;;
{% endif %}
{% if pack == 1 and (dy == -1 or (dy == 1 and stride == 1)) %}
BEQ LR12 CR0 end_chunk_{{tag}} ;;
{% endif %}
{% endif %}
{% if whole_tiles and pack > 1 %}
{# Pipeline across row boundaries. Do not issue a lookahead on the final row. #}
row_{{tag}}:
LD.MULT R0 LR8 {{cr.in0}} ; SET LR8 LR6 ; SET LR9 LR7 ; ADD LR6 LR6 {{cr.steps}}.H ;;
stream_{{tag}}:
MULT.RC.VV LR0 R0 0 LR0 {{dot}} {{qi}} ; AGG.SUM LR9 {{dot}} ; INC LR9 {{out0_d3-width+1}} ; LD.MULT R0 LR8 {{cr.in0}} ; ADD LR8 LR8 {{cr.steps}}.L {% if width > 32 %}; INC LR10 {{width - 3}}{% endif %} ;;
{% if width > 32 %}
pixels_{{tag}}:
{{mac(true, '; DEC LR10 1 ; BNE LR10 CR1 pixels_' ~ tag)}}
{% else %}
{% for x in range(width - 3) %}
{{mac(true)}}
{% endfor %}
{% endif %}
{{mac(true, '; DEC LR12 1 ; BEQ LR12 CR1 finish_' ~ tag)}}
MULT.RC.VV LR0 R0 0 LR0 {{dot}} {{qi}} ; AGG.SUM LR9 {{dot}} ; INC LR9 1 ; LD.MULT R0 LR8 {{cr.in0}} ; SET LR8 LR6 ; ADD LR6 LR6 {{cr.steps}}.H ; B stream_{{tag}} ;;
finish_{{tag}}:
{{mac()}}
{% else %}
row_{{tag}}:
{% if whole_tiles %}
LD.MULT R0 LR8 {{cr.in0}} ; SET LR8 LR6 ; SET LR9 LR7 ; DEC LR12 1 ;;
{% else %}
{% if dy == -1 %}BLT.S LR14 CR0 next_row_{{tag}} ;;{% endif %}
BGE.S LR14 {{bound}} end_chunk_{{tag}} ; SET LR10 CR0 ;;
LD.MULT R0 LR8 {{cr.in0}} ; SET LR8 LR6 ; SET LR9 LR7 ;;
{% endif %}
{% if width <= 32 %}
{% for x in range(width - 1) %}
{{mac(true)}}
{% endfor %}
{% else %}
INC LR10 {{width-1}} ;;
pixel_{{tag}}:
{{mac(true, '; DEC LR10 1 ; BNE LR10 CR1 pixel_' ~ tag)}}
{% endif %}
{% set row_step = '; ADD LR6 LR6 ' ~ cr.steps ~ '.H ; INC LR7 ' ~ out0_d3 %}
{% if whole_tiles %}
{{mac(false, row_step ~ ' ; BNE LR12 CR0 row_' ~ tag)}}
{% else %}
{{mac(false, row_step)}}
advance_row_{{tag}}:
INC LR14 {{stride}} ; DEC LR12 1 ; BNE LR12 CR1 row_{{tag}} ;;
{% if dy == -1 %}
B end_chunk_{{tag}} ;;
next_row_{{tag}}:
ADD LR6 LR6 {{cr.steps}}.H ; INC LR7 {{out0_d3}} ; B advance_row_{{tag}} ;;
{% endif %}
{% endif %}
{% endif %}
end_chunk_{{tag}}:
{% if chunks > 1 %}
BGE.S LR15 {{cr.last_chunk}} next_tap_{{tag}} ; INC LR15 1 ;;
LD.MULT.CYCLIC LR4 {{cr.weights}} LR0 ; INC LR4 1 ; B chunk_{{tag}} ;;
next_tap_{{tag}}:
{% endif %}
{% endmacro %}

{# LR1/LR2 are the input y and input row address of the tile origin.
   LR13 is the spatial tile number; output rows are channel-major. #}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR13 CR0 ;;
tile:
SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 LR13 ;;
DEC LR4 1 ;;
output:
{% if bias %}
LD.MULT R0 LR4 {{cr.weights}} ; INC LR4 1 ;;
{% endif %}
MULT.EE LR0 {{'CR1' if bias else 'CR0'}} 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST {% if not bias %}; INC LR4 1{% endif %} ;;
{% for dy in range(-1,2) %}{% for dx in range(-1,2) %}
{{tap(dy, dx)}}
{% endfor %}{% endfor %}
{% if out0_d2 % pack %}
BEQ LR13 {{cr.last}} tail_store ;;
{% endif %}
ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.spatial}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{% if out0_d2 % pack %}
B advance ;;
tail_store:
ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.spatial}}.H {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
advance:
{% endif %}
ADD LR5 LR5 {{cr.counts}}.H ; INC LR3 1 ;;
BLT.S LR3 {{cr.counts}}.L output ;;
ADD LR1 LR1 {{cr.tile_step}}.H ; ADD LR2 LR2 {{cr.tile_step}}.L ; INC LR13 1 ;;
BLT.S LR13 {{cr.counts}}.H tile ;;
HALT ;;
