{% set dw = groups == cin == cout %}
{% set ic = (in0_d1 + 127)//128 %}
{% set oc = (out0_d1 + 127)//128 %}
{% set pc = 1 if dw else ic %}
{% set wp = in0_d3 + 2*padding %}
{% set clipped = dw and padding < [kh,kw]|min and (out0_d2-1)*stride-padding < in0_d2 and (out0_d3-1)*stride-padding < in0_d3 %}
{% set direct = not dw and kh == 3 and kw == 3 and stride == 1 and padding == 1 and in0_d3 >= 3 %}
{% set dw_digits = 2 if clipped and oc > 1 and ([in0_d2,in0_d3]|min <= 8 or stride == 2 or 0 < cout%128 <= 32) else 1 %}
{% set dense_split = not dw and not direct and cin <= 8 %}
{% set ds = cr.ds128 ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qw = cr.qf_weights ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro step(r,n) %}
{% for k in range(0,n,255) %}
 INC {{ r }} {{ [255,n-k]|min }} ;;
{% endfor %}
{% endmacro %}
{# Each horizontal region has a fixed set of valid taps. Clip vertical
   bounds once per scanline and pipeline the next input through R0. #}
{% macro dw_region(tag, first, end, count) %}
 {% if count > 0 %}
 SET LR9 CR0 ; SET LR14 CR0 ;;
 {{ step('LR14',count-1) }}
dw_pixel_{{tag}}:
 LD.MULT.CYCLIC LR3 {{cr.weights}} LR0 ; SET LR4 LR5 ; SET LR12 LR13 ;;
 ADD LR10 LR3 CR1 ; LD.MULT.CYCLIC LR10 {{cr.weights}} LR0 ; MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qw}} ; ACC.ADD.FIRST {% if first %}; INC LR4 {{first*ic}}{% endif %} ;;
 LD.MULT R0 LR4 {{cr.in0}} ; SET LR10 LR6 ; MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qw}} ; ACC.ADD ;;
dw_ky_{{tag}}:
 {% for x in range(first,end) %}
 INC LR10 {{1+first*dw_digits if loop.first else 1}} ; LD.MULT.CYCLIC LR10 {{cr.weights}} LR0 {% if dw_digits == 1 and loop.last %}; ADD LR4 LR4 {{cr.window_jump}} ; INC LR12 1 ; BEQ LR12 LR11 dw_last_{{tag}}{% endif %} ;;
 {% if dw_digits == 2 %}
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qw}} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.weights}} LR0 {% if loop.last %}; ADD LR4 LR4 {{cr.window_jump}} ; INC LR12 1 ; BEQ LR12 LR11 dw_last_{{tag}}{% endif %} ;;
 {% endif %}
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qw}} ; ACC.ADD ; LD.MULT R0 LR4 {{cr.in0}}
 {% if not loop.last %}; INC LR4 {{ic}}
 {% else %}{% if end-first > 1 %}; DEC LR4 {{(end-first-1)*ic}}{% endif %}
 {% if end < kw %}; INC LR10 {{(kw-end)*dw_digits}}{% endif %} ; B dw_ky_{{tag}}{% endif %} ;;
 {% endfor %}
dw_last_{{tag}}:
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qw}} ; ACC.ADD ;;
 MULT.VE LR1 CR1 0 LR0 {{ds}} {{qw}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ds}} {{qo}} {{cr.out0}} LR8 ; INC LR8 {{oc}} ; INC LR5 {{stride*ic}} ; INC LR9 1 ; BLT.S LR9 LR14 dw_pixel_{{tag}} ;;
 {% endif %}
{% endmacro %}
{% macro dense_tap(x,c,lanes) %}
 {% if dense_split %}
 SET LR14 CR0 ; LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ; DEC LR13 1 ;;
 DEC LR14 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 {% for i in range(lanes) %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ds}} {{qw}} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ; INC LR13 1 ; INC LR14 1 ;;
 {# The first multiply of each pair advances into the lane for both digits. #}
 MULT.RC.VE LR0 LR14 0 LR0 {{ds}} {{qw}} ; ACC.ADD ; {% if not loop.last %}LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;{% endif %} INC LR13 1 ;;
 {% endfor %}
 {% elif lanes <= 32 %}
 SET LR14 CR0 ; LD.MULT R0 LR4 {{ cr.in0 if direct else cr.pad }} ; INC LR4 1 ; DEC LR13 1 ;;
 DEC LR14 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 {% for i in range(lanes-1) %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; INC LR14 1 ;;
 {% endfor %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; INC LR14 1 ;;
 {% else %}
 SET LR14 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR4 {{ cr.in0 if direct else cr.pad }} ; INC LR4 1 ;;
 DEC LR14 1 ; INC LR15 {{ lanes }} ; DEC LR13 1 ;;
 DEC LR15 3 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 {% if lanes > 1 %}
scalar_{{ x }}_{{ c }}:
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; INC LR14 1 ; BLT.S LR14 LR15 scalar_{{ x }}_{{ c }} ;;
 {% endif %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; INC LR14 1 ;;
 {% endif %}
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
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR15 CR0 ;;
 INC LR3 1 ; LD.MULT R1 LR15 {{ cr.weights }} ;;
{% if clipped %}
dw_chunk:
 SET LR15 LR2 ; SET LR8 LR2 ; SET LR7 CR0 ;;
 DEC LR8 {{oc}} {% if padding %}; DEC LR7 {{padding}}{% endif %} ;;
 {% for k in range(0,padding*(in0_d3+1)*ic,255) %}
 DEC LR15 {{[255,padding*(in0_d3+1)*ic-k]|min}} ;;
 {% endfor %}
dw_scanline:
 SET LR5 LR15 ; SET LR13 LR7 ; ADD LR6 LR3 CR1 ;;
 SET LR11 LR7 ;;
 {% if kh > 1 %}INC LR11 {{kh-1}} ;;{% endif %}
 BLT.S LR11 {{cr.tail_base}} dw_clip_top ;;
 SET LR11 {{cr.tail_base}} ;;
dw_clip_top:
 {% if padding %}
 BGE.S LR13 CR0 dw_scan_ready ;;
dw_next_top:
 ADD LR5 LR5 {{cr.window_jump}} ; INC LR6 {{kw*dw_digits}} ; INC LR13 1 ;;
 BLT.S LR13 CR0 dw_next_top ;;
dw_scan_ready:
 {% endif %}
 {% set left = [out0_d3,(padding+stride-1)//stride]|min %}
 {% set right = [left,[out0_d3,(in0_d3+padding-kw)//stride+1]|min]|max %}
 {% for x in range(left) %}
 {{ dw_region('l'~x,padding-x*stride,[kw,in0_d3+padding-x*stride]|min,1) }}
 {% endfor %}
 {{ dw_region('mid',0,kw,right-left) }}
 {% for x in range(right,out0_d3) %}
 {{ dw_region('r'~x,0,in0_d3+padding-x*stride,1) }}
 {% endfor %}
 {% if stride == 2 %}ADD LR15 LR15 {{cr.window_jump}} ;;{% endif %}
 ADD LR15 LR15 {{cr.window_jump}} ; INC LR7 {{stride}} ; BLT.S LR7 {{cr.scan_end}} dw_scanline ;;
 INC LR2 1 ; ADD LR3 LR3 {{cr.weight_block}} ; SET LR14 CR0 ;;
 INC LR14 {{oc}} ;;
 BLT.S LR2 LR14 dw_chunk ;;
 HALT ;;
{% else %}
{% if not direct %}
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
{% endif %}
output_chunk:
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 SET LR8 LR2 ; SET LR10 CR0 ;;
 DEC LR8 {{ oc }} ; DEC LR5 1 ;;
{% if direct %}
 {# LR5 is one row before the untrimmed window origin. #}
 {% for k in range(0,(in0_d3+1)*ic,255) %}
 DEC LR5 {{ [255,(in0_d3+1)*ic-k]|min }} ;;
 {% endfor %}
{% endif %}
 {{ step('LR10',out0_d3-1) }}
pixel:
 SET LR4 LR5 ; SET LR13 LR3 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ;;
{% if dw %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ;;
 LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ;;
{% macro depth_tap(t,last) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; {% if not last %}LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; {% if (t+1) % kw == 0 %}ADD LR4 LR4 {{ cr.window_jump }} ;{% endif %}{% endif %} ;;
 {% if not last %}LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ;;{% endif %}
{% endmacro %}
{% for t in range(kh*kw) %}{{ depth_tap(t,loop.last) }}{% endfor %}
{% else %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; INC LR13 1 ;;
{% if direct %}
 {% if 0 < cout % 128 <= 32 %}
  SET LR15 CR0 ;;
  INC LR15 {{ oc - 1 }} ;;
   BNE LR2 LR15 dense_regular ;;
   {% if cin > 256 %}
   {# Keep output-oriented weight quantization on the top border. #}
   BEQ LR7 CR0 dense_regular ;;
   {% endif %}
  MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; SET LR9 LR7 ; SET LR12 LR7 ;;
  DEC LR9 1 ; INC LR12 1 ; SET LR13 {{ cr.tail_base }} ;;
  DEC LR13 1 ;;
tail_y:
  BLT.S LR9 CR0 tail_skip_y ;;
   BGE.S LR9 {{ cr.scan_end }} tail_skip_y ;;
  {% for x in range(3) %}
  {% if x != 1 %}
  BNE LR6 {{ 'CR0' if x == 0 else 'LR10' }} tail_x{{ x }} ;;
  INC LR4 {{ ic }} ; INC LR13 {{ ic * (cout % 128) }} ;;
  B tail_end{{ x }} ;;
tail_x{{ x }}:
  {% endif %}
  {% for c in range(ic) %}
  LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SET LR14 CR0 ;;
  DEC LR14 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
  {% if cout % 128 > 1 %}
  SET LR15 CR0 ;;
  {% if cout % 128 > 2 %}INC LR15 {{ (cout % 128) - 3 }} ;;{% else %}DEC LR15 1 ;;{% endif %}
tail_loop_{{ x }}_{{ c }}:
  MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; AGG.SUM LR14 {{ ds }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; INC LR14 1 ; BLT.S LR14 LR15 tail_loop_{{ x }}_{{ c }} ;;
  {% endif %}
  MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; AGG.SUM LR14 {{ ds }} ; INC LR14 1 ;;
  {% endfor %}
  {% if x != 1 %}tail_end{{ x }}:{% endif %}
  {% endfor %}
  {{ step('LR4',(in0_d3-3)*ic) }}
  B tail_next_y ;;
tail_skip_y:
  {{ step('LR4',in0_d3*ic) }}
  {{ step('LR13',3*ic*(cout % 128)) }}
tail_next_y:
  INC LR9 1 ; BLT.S LR9 LR12 tail_y ;;
  B dense_finish ;;
dense_regular:
 {% endif %}
  {# Skip out-of-bounds taps without touching input memory or changing weight order. #}
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; SET LR9 LR7 ; SET LR12 LR7 ;;
 DEC LR9 1 ; INC LR12 1 ;;
direct_y:
 BLT.S LR9 CR0 skip_y ;;
  BGE.S LR9 {{ cr.scan_end }} skip_y ;;
 {% for x in range(3) %}
 {% if x != 1 %}
 BNE LR6 {{ 'CR0' if x == 0 else 'LR10' }} valid_x{{ x }} ;;
 INC LR4 {{ ic }} ; INC LR13 {{ [255,cin]|min }} ;;
 {{ step('LR13',[0,cin-255]|max) }}
 B end_x{{ x }} ;;
valid_x{{ x }}:
 {% endif %}
 {% for c in range(ic) %}
 {{ dense_tap(x,c,[128,cin-128*c]|min) }}
 {% endfor %}
 {% if x != 1 %}
end_x{{ x }}:
 {% endif %}
 {% endfor %}
 {{ step('LR4',(in0_d3-3)*ic) }}
 B next_y ;;
skip_y:
 {{ step('LR4',in0_d3*ic) }}
 {{ step('LR13',3*cin) }}
next_y:
 INC LR9 1 ; BLT.S LR9 LR12 direct_y ;;
{% else %}
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; SET LR9 CR0 ; SET LR12 CR0 ;;
 INC LR12 {{ kh }} ;;
kernel_y:
{% for x in range(kw) %}
{% for c in range(ic) %}
{{ dense_tap(x,c,[128,cin-128*c]|min) }}
{% endfor %}
{% endfor %}
 ADD LR4 LR4 {{ cr.window_jump }} ; INC LR9 1 ;;
 BLT.S LR9 LR12 kernel_y ;;
 {% endif %}
 {% endif %}
dense_finish:
  MULT.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.MAX ;;
 ACTIVATE.QUANTIZE generic {{ ds }} {{ qo }} {{ cr.out0 }} LR8 ; INC LR8 {{ oc }} ; INC LR5 {{ stride*pc }} ; INC LR6 1 ; BLT.S LR6 LR10 pixel ;;
 INC LR7 1 ; SET LR6 CR0 ;;
 {% if not direct %}{{ step('LR5',stride*(wp-out0_d3)*pc) }}{% endif %}
 BLT.S LR7 {{ cr.scan_end }} pixel ;;
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ; SET LR15 CR0 ;;
 INC LR15 {{ oc }} ;;
 BLT.S LR2 LR15 {{ 'stage_plane' if dw else 'output_chunk' }} ;;
 HALT ;;
{% endif %}
