{% set dw = groups == cin == cout %}
{% set ic = (in0_d1 + 127)//128 %}
{% set oc = (out0_d1 + 127)//128 %}
{% set pc = 1 if dw else ic %}
{% set wp = in0_d3 + 2*padding %}
{% set ds = cr.ds128 ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qw = cr.qf_weights ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set tail4 = groups == 1 and stride == 1 and h == 8 and w == 8 and in0_d2 == 8 and in0_d3 == 8 and out0_d2 == 8 and out0_d3 == 8 and oc == 2 and cout % 128 == 32 %}
{% set residuals = 2 if tail4 else (4 if not dw and out0_d2*out0_d3 <= 64 else 5) %}
{% set pixel_residuals = residuals %}
{# A wide exponent preserves small spill corrections with fewer transpose passes. #}
{% set wide = cr.ds128 ~ '.H' if tail4 else qi %}
{% set triple = not dw and out0_d2*out0_d3 > 256 and cin > 3 %}
{% set skip_edges = not dw and stride == 1 and out0_d2 == in0_d2 and out0_d3 == in0_d3 and out0_d2 > 1 and out0_d3 > 1 and out0_d2*out0_d3 <= 64 %}
{% macro step(r,n) %}
{% for k in range(0,n,255) %}
 INC {{ r }} {{ [255,n-k]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro pad_store(src) %}
 MULT.VE LR0 {{ src }} 0 LR0 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.pad }} LR9 ; INC LR9 1
{%- endmacro %}
{% macro zeros(label,count) %}
{% if count %}
 SET LR14 CR0 ; SET LR15 CR0 ;;
 {{ step('LR15',count-1) }}
{{ label }}:
 {{ pad_store('CR0') }} ; INC LR14 1 ; BLT.S LR14 LR15 {{ label }} ;;
{% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
 INC LR1 128 ; DEC LR13 1 ;;
{% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut }} LR13 ; INC LR13 1 ;;
{% endfor %}
 SET LR2 CR0 ; SET LR3 CR0 ;;
stage_plane:
 SET LR9 CR0 ; SET LR10 LR2 ; SET LR7 CR0 ;;
 DEC LR9 1 ; SET LR11 CR0 ;;
 {{ step('LR11',in0_d3*pc-2) }}
 {{ zeros('top',(wp+1)*padding*pc) }}
 SET LR12 CR0 ;;
 {{ step('LR12',in0_d2) }}
copy_y:
 SET LR6 CR0 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% if in0_d3*pc > 1 %}
copy_x:
 {{ pad_store('CR1') }} ; LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR6 1 ; INC LR10 {{ ic if dw else 1 }} ; BLT.S LR6 LR11 copy_x ;;
{% endif %}
 {{ pad_store('CR1') }} ; INC LR10 {{ ic if dw else 1 }} ;;
 {{ zeros('edges',2*padding*pc) }}
 INC LR7 1 ;;
 BLT.S LR7 LR12 copy_y ;;
 {{ zeros('bottom',(wp-1)*padding*pc) }}
output_chunk:
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 SET LR8 LR2 ; SET LR10 CR0 ;;
 SET LR11 CR0 ;;
 {{ step('LR11',out0_d2) }}
 DEC LR8 {{ oc }} ; DEC LR5 1 ;;
 {{ step('LR10',out0_d3-1) }}
pixel:
 SET LR4 LR5 ; SET LR13 LR3 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ;;
{% if dw %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
{% macro depth_tap(t,last) %}
 {% if t and t % kw == 0 %}ADD LR4 LR4 {{ cr.window_jump }} ;;{% endif %}
 LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ;;
 {% for j in range(3) %}
 {% set slot = 'LR1' if (t+j) % 2 == 0 else 'LR0' %}
 MULT.RC.VV {{ slot }} R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; {% if not last or loop.first %}LD.MULT.CYCLIC LR13 {{ cr.weights }} {{ slot }} ; INC LR13 1 ;{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% for t in range(kh*kw) %}{{ depth_tap(t,loop.last) }}{% endfor %}
{% else %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; {% if not triple %}INC LR13 1 ;{% endif %} ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; SET LR9 CR0 ; SET LR12 CR0 ; {% if triple %}LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;{% endif %} ;;
 {% if triple %}MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ;;{% endif %}
 INC LR12 {{ kh }} ;;
{% if skip_edges %}
 {# Omit all-zero top/bottom tap rows without changing weight order. #}
 SET LR15 LR11 ;;
 DEC LR15 1 ; BEQ LR7 CR0 skip_top ;;
 BNE LR7 LR15 kernel_y ;;
 DEC LR12 1 ; BEQ CR0 CR0 kernel_y ;;
skip_top:
 INC LR9 1 ; INC LR4 {{ wp*pc }} ;;
 {{ step('LR13',2*kw*cin) }}
{% endif %}
kernel_y:
{% macro dense_tap(x,c) %}
 {% set lanes = [128,cin-128*c]|min %}
 SET LR14 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ;;
 DEC LR14 1 ; INC LR15 {{ lanes }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ;;
 {% if lanes > 1 %}
 DEC LR15 2 ;;
scalar_{{ x }}_{{ c }}:
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR14 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 MULT.RC.VE LR1 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ; {% if not triple %}BLT.S LR14 LR15 scalar_{{ x }}_{{ c }} ;{% endif %} ;;
 {% if triple %}MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; BLT.S LR14 LR15 scalar_{{ x }}_{{ c }} ;;{% endif %}
 {% endif %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR14 1 ; INC LR13 1 ;;
 MULT.RC.VE LR1 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; {% if triple %}LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;{% endif %} ;;
 {% if triple %}MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ;;{% endif %}
{% endmacro %}
 {% for x in range(kw) %}
 {% if skip_edges and x != 1 %}
 BNE LR6 {{ 'CR0' if x == 0 else 'LR10' }} live_tap_{{ x }} ;;
 INC LR4 {{ pc }} ;;
 {{ step('LR13',2*cin) }}
 BEQ CR0 CR0 next_tap_{{ x }} ;;
 live_tap_{{ x }}:
 {% endif %}
 {% for c in range(ic) %}{{ dense_tap(x,c) }}{% endfor %}
 {% if skip_edges and x != 1 %}next_tap_{{ x }}:{% endif %}
 {% endfor %}
 ADD LR4 LR4 {{ cr.window_jump }} ; INC LR9 1 ;;
 BLT.S LR9 LR12 kernel_y ;;
{% endif %}
  ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.tmp }} LR8 ; INC LR8 {{ oc }} ;;
{% if residuals %}
 SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
 {{ step('LR14',[(out0_d2*out0_d3*oc)//255 - 1, 0]|max) }}
 {% if (out0_d2*out0_d3*oc)//255 %}
res_stride_loop:
 INC LR12 255 ; INC LR13 1 ; BLT.S LR13 LR14 res_stride_loop ;;
 {% endif %}
 {{ step('LR12',(out0_d2*out0_d3*oc)%255) }}
 SET LR13 LR8 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
   {% for j in range(pixel_residuals) %}
  MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ qi if loop.first else wide }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ wide }} {{ cr.residual }} LR13 ;;
 {% if not loop.last %}
 LD.MULT R0 LR13 {{ cr.residual }} ;;
 ADD LR13 LR13 LR12 ;;
 {% endif %}
 {% endfor %}
{% endif %}
  INC LR5 {{ stride*pc }} ; INC LR6 1 ; BLT.S LR6 LR10 pixel ;;
 INC LR7 1 ; SET LR6 CR0 ;;
 {{ step('LR5',stride*(wp-out0_d3)*pc) }}
 BLT.S LR7 LR11 pixel ;;
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ; SET LR15 CR0 ;;
 INC LR15 {{ oc }} ;;
{% if tail4 %}
 DEC LR15 1 ;;
 BEQ LR2 LR15 tail_stage ;;
{% endif %}
 BLT.S LR2 LR15 {{ 'stage_plane' if dw else 'output_chunk' }} ;;
{% if tail4 %}
tail_stage:
  {# Each staged row holds eight vertical pixels replicated across 16 lanes.
     Assemble two 32-wide panels, then compact each panel to 16-wide. #}
  SET LR0 CR0 ; SET LR10 CR1 ; SET LR11 CR0 ;;
  SET LR12 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
  INC LR11 2 ; INC LR12 3 ; INC LR9 199 ;;
  SET LR7 CR0 ; SET LR8 CR0 ; SET LR2 CR0 ;;
  INC LR7 7 ; INC LR2 128 ;;
tail_stage_x:
  SET LR6 LR5 ;;
  {% for chunk in range(ic) %}
  SET LR1 CR0 ; SET LR15 CR0 ;;
  INC LR15 {{[128,cin-128*chunk]|min - 1}} ;;
  SET LR4 LR6 ; LD.MULT R0 LR6 {{cr.in0}} ;;
tail_stage_c_{{chunk}}:
  {% for q in range(8) %}
  MULT.EE LR1 CR1 0 LR0 {{ds}} {{qi}} ; ACC.STRIDE 32 on on {{['LR0','LR10','LR11','LR12'][q%4]}} ;
  {% if not loop.last %}INC LR4 {{8*ic}} ; LD.MULT R0 LR4 {{cr.in0}} ;{% endif %}
  {% if q == 3 or q == 7 %}ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.pad}} {{'LR0' if q == 3 else 'LR10'}} ;{% endif %}
  {% if loop.last %}LD.MULT R1 LR0 {{cr.pad}} ; SET LR4 LR6 ;{% endif %} ;;
  {% endfor %}
  MULT.VE LR2 CR1 0 LR0 {{ds}} {{qi}} ; ACC.STRIDE 32 on off LR0 ; LD.MULT R0 LR10 {{cr.pad}} ; INC LR9 1 ;;
  MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.STRIDE 32 on off LR11 ; LD.MULT R0 LR6 {{cr.in0}} ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.pad}} LR9 ; INC LR1 1 ; BLT.S LR1 LR15 tail_stage_c_{{chunk}} ;;
  {% if not loop.last %}INC LR6 1 ;;{% endif %}
  {% endfor %}
  INC LR5 {{ic}} ; INC LR8 1 ; BLT.S LR8 LR7 tail_stage_x ;;
  {{ pad_store('CR0') }} ;;
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
  SET LR7 CR0 ; SET LR10 CR0 ; SET LR12 CR0 ;;
  DEC LR1 16 ; INC LR2 16 ; INC LR12 15 ;;
  INC LR10 7 ; SET LR13 CR0 ; SET LR14 CR0 ;;
  {{ step('LR7',cin) }}
  INC LR14 200 ;;
 tail_block:
  SET LR8 CR0 ; SUB LR9 LR14 LR7 ; SET LR15 CR0 ;;
  INC LR15 128 ;;
 tail_column:
  SET LR6 LR3 ; SET LR4 LR9 ; SET LR11 CR0 ;;
  LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ;;
  MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qw}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR15 ; INC LR6 1 ; INC LR11 3 ;;
  MULT.RC.VE LR15 CR1 0 LR0 {{ds}} {{qw}} ; ACC.ADD ; BZ LR8 tail_left ;;
  BNE LR8 LR10 tail_x_tap ;;
  DEC LR11 1 ; B tail_x_tap ;;
 tail_left:
  ADD LR4 LR4 LR7 ; DEC LR11 1 ;;
  {{step('LR6',6*cin)}}
 tail_x_tap:
  ADD LR5 LR4 LR7 ; LD.MULT.CYCLIC LR4 {{cr.pad}} LR0 ;;
  DEC LR5 1 ;;
 tail_channel:
  {# A single cyclic input load feeds all three vertical taps. The folded
     weights mask the first/last vertical segment for the shifted taps. #}
  LD.MULT R0 LR6 {{cr.weights}} ; INC LR6 1 ;;
  {% for t in range(6) %}
  MULT.RC.VV {{['LR1','LR0','LR2'][t//2]}} {{'R1' if t%2 else 'R0'}} 0 LR0 {{ds}} {{qw}} ; ACC.ADD ;
  {% if not loop.last %}LD.MULT {{'R0' if t%2 else 'R1'}} LR6 {{cr.weights}} ; INC LR6 1 ;
  {% else %}LD.MULT.CYCLIC LR4 {{cr.pad}} LR0 ; INC LR4 1 ; BLT.S LR4 LR5 tail_channel ;{% endif %} ;;
  {% endfor %}
  DEC LR11 1 ; BNE LR11 CR1 tail_x_tap ;;
  ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.pad}} LR12 ; INC LR12 1 ;;
  {% for j in range(2) %}
  LD.MULT R0 LR12 {{cr.pad}} ;;
  MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi if loop.first else wide}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ds}} {{wide}} {{cr.pad}} LR12 ; INC LR12 1 ;;
  {% endfor %}
  INC LR8 1 ; ADD LR9 LR9 LR7 ; BLT.S LR8 LR10 tail_column ;;
  ADD LR3 LR3 {{cr.weight_block}} ; INC LR13 1 ; BLT.S LR13 CR1 tail_block ;;
{% endif %}

{# Transpose channel-major lanes into spatial-major lanes. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ;;
 DEC LR3 1 ;;
 SET LR11 CR0 ; SET LR9 CR0 ; SET LR8 CR0 ;;
 SET LR6 CR0 ;;
 {{ step('LR6',out0_d2) }}
 {{ step('LR8',out0_d3) }}
 DEC LR8 1 ;;
transpose_area:
 ADD LR11 LR11 LR6 ; INC LR9 1 ; BLT.S LR9 LR8 transpose_area ;;
 SET LR9 LR11 ;;
 {% for k in range(oc-1) %}ADD LR9 LR9 LR11 ;;{% endfor %}
transpose_channel:
 SET LR4 CR0 ; SET LR5 LR2 ;;
transpose_tile:
 SET LR10 LR5 ;;
{% macro scatter(name,base,f) %}
 SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
 SET LR15 CR0 ;;
 SET LR7 CR0 ; SET LR8 CR0 ;;
 {% set n = [128,out0_d2*out0_d3]|min %}
 {{ step('LR8',n) }}
 MULT.VE LR0 CR0 0 LR14 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ base }} ; {% if n > 1 %}DEC LR8 1 ;{% endif %} ;;
  MULT.EE LR1 CR1 0 LR14 {{ ds }} {{ f }} ; ACC.RESHAPE LRD14 LRD12 0 ; INC LR5 {{ oc }} ; {% if n > 1 %}INC LR7 1 ; LD.MULT R0 LR5 {{ base }} ;{% endif %} ;;
 {% if n > 1 %}
transpose_lane_{{ name }}:
  MULT.EE LR1 CR1 0 LR14 {{ ds }} {{ f }} ; ACC.RESHAPE LRD14 LRD12 0 ; INC LR5 {{ oc }} ; INC LR7 1 ; ADDBI LRD12 1 ; LD.MULT R0 LR5 {{ base }} ; BLT.S LR7 LR8 transpose_lane_{{ name }} ;;
 {% endif %}
 {{ step('LR4',n) }}
 {% endmacro %}
 {% macro tail_scatter(name,j,f) %}
  SET LR12 LR0 ; SET LR13 LR1 ; SET LR5 LR8 ;;
  ADD LR14 LR0 LR0 ; ADD LR15 LR1 LR1 ; SET LR7 CR0 ;;
  ADDB LRD14 LR4 ; {% if j %}INC LR5 {{j}} ;{% endif %} ;;
  SET LR10 CR0 ; LD.MULT R0 LR5 {{cr.pad}} ;;
  INC LR10 6 ;;
  MULT.VE LR7 CR1 0 LR7 {{ds}} {{f}} ; ACC.RESHAPE LRD14 LRD12 0 ; LD.MULT R0 LR5 {{cr.pad}} ; INC LR5 3 ;;
 tail_scatter_{{name}}:
  MULT.VE LR7 CR1 0 LR7 {{ds}} {{f}} ; ACC.RESHAPE LRD14 LRD12 0 ; ADDBI LRD12 1 ; LD.MULT R0 LR5 {{cr.pad}} ; INC LR5 3 ; DEC LR10 1 ; BNZ LR10 tail_scatter_{{name}} ;;
  SET LR14 CR0 ;;
 {% endmacro %}
 {% macro transpose_store(tail) %}
 {% if tail %}{{ tail_scatter('high',0,qi) }}{% else %}{{ scatter('high',cr.tmp,qi) }}{% endif %}
{% if not residuals %}
 ACTIVATE.QUANTIZE generic {{ cr.ds_tail }}.L {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% else %}
 SET LR6 CR0 ;;
 ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.pad }} LR6 ;;
 LD.MULT R0 LR6 {{ cr.pad }} ;;
 MULT.VE LR6 CR1 0 LR14 {{ ds }} {{ qi }} ; ACC.SUB ;;
  INC LR6 {{ residuals + 1 }} ;;
 ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.pad }} LR6 ;;
    {% for j in range(pixel_residuals) %}
  {% if tail %}
   {{ tail_scatter(j,j+1,wide) }}
  {% else %}
  SET LR5 LR10 ; DEC LR4 {{ [128,out0_d2*out0_d3]|min }} ;;
  {% for k in range(j) %}ADD LR5 LR5 LR9 ;;{% endfor %}
   {{ scatter('low' ~ j,cr.residual,wide) }}
  {% endif %}
 SET LR6 CR0 ;;
 INC LR6 {{ j+1 }} ;;
 ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.pad }} LR6 ;;
 LD.MULT R0 LR6 {{ cr.pad }} ;;
 SET LR7 CR0 ;;
 MULT.VE LR7 CR1 0 LR14 {{ ds }} {{ qi }} ; ACC.SUB ;;
  INC LR6 {{ residuals + 1 }} ;;
 ACTIVATE.QUANTIZE identity {{ ds }} {{ qi }} {{ cr.pad }} LR6 ;;
 {% endfor %}
  SET LR6 CR0 ;;
  LD.MULT R0 LR6 {{ cr.pad }} ;;
  MULT.VE LR6 CR1 0 LR14 {{ ds }} {{ qi }} ; ACC.ADD.FIRST ;;
   {% for j in range(1 + residuals + pixel_residuals) %}
 INC LR6 1 ;;
 LD.MULT R0 LR6 {{ cr.pad }} ;;
 SET LR7 CR0 ;;
 MULT.VE LR7 CR1 0 LR14 {{ ds }} {{ qi }} ; ACC.ADD {% if loop.last %}; ACTIVATE.QUANTIZE generic {{ cr.ds_tail ~ '.L' if out0_d2 * out0_d3 < 128 else ds }} {{ qo }} {{ cr.out0 }} LR3 ; INC LR3 1 {% endif %};;
 {% endfor %}
{% endif %}
  {% if out0_d2 * out0_d3 > 128 %}
 SET LR5 LR10 ;;
 {{ step('LR5',128*oc) }}
 BLT.S LR4 LR11 transpose_tile ;;
 {% endif %}
 {% endmacro %}
 {{ transpose_store(false) }}
 INC LR0 1 ; INC.MODP2 LR1 CR1 7 ;;
 BNE LR1 CR0 transpose_same ;;
 INC LR2 1 ;;
transpose_same:
 SET LR6 CR0 ;;
  {{ step('LR6',128 if tail4 else cout) }}
  BLT.S LR0 LR6 transpose_channel ;;
 {% if tail4 %}
  {# Indices [0,8,...,56] for scattering one complete output column. #}
  SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
  SET LR8 CR0 ; SET LR11 CR0 ;;
  INC LR0 24 ; INC LR8 16 ; INC LR11 15 ;;
  {% for b in [16,8,0] %}
   {% for k in range(8) %}ADD LR0 LR0 LR0 ;;{% endfor %}
   {% if b %}INC LR0 {{b}} ;;{% endif %}
  {% endfor %}
  SET LR6 LR0 ;;
  ADDBI LRD0 32 ;;
  SET LR1 LR0 ; SET LR0 LR6 ;;
 tail_transpose_block:
  SET LR4 CR0 ;;
 tail_transpose_channel:
  {{ transpose_store(true) }}
  INC LR4 1 ; BLT.S LR4 LR11 tail_transpose_channel ;;
  INC LR8 24 ; INC LR2 1 ; BLT.S LR2 CR1 tail_transpose_block ;;
 {% endif %}
  HALT ;;
