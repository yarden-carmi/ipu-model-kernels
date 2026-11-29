{% set in1_d1 = in0_d1 %}
{% set in1_d2 = in0_d2 %}
{% set in1_d3 = in0_d3 %}
{% set dw = groups == cin == cout %}
{% set ic = (in1_d1 + 127)//128 %}
{% set oc = (out0_d1 + 127)//128 %}
{% set pc = 1 if dw else ic %}
{% set wp = in1_d3 + 2*padding %}
{% set ds = cr.ds128 ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qw = cr.qf_weights ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set skip_border = not dw and kh == 3 and kw == 3 and padding == 1 and stride == 1 and in1_d2 == out0_d2 and in1_d3 == out0_d3 and in1_d2 > 1 and in1_d3 > 1 %}
{% set balanced = not dw and in1_d2*in1_d3 == 256 %}
{% set tap_rows = (weight_block-2-2*(balanced|int))//(kh*kw) %}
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
{% macro lut_row(i) %}
 LD.LUT {{ i }} {{ cr.lut }} LR13 ; INC LR13 1 ;;
{% endmacro %}
{% for i in range(5) %}{{ lut_row(i) }}{% endfor %}
 SET LR2 CR0 ; SET LR3 CR0 ;;
{% if direct %}
{# Keep the two bias parts and both center coefficients resident. #}
{% macro direct_pixel(y0,x0,loop_label) %}
 {% set taps = [] %}
 {% for y in range(y0,3) %}{% for x in range(x0,3) %}
 {% set _ = taps.append(y*3+x) %}
 {% endfor %}{% endfor %}
 {% macro loc(p,t) %}
 {% if t//3 != p//3 %}ADD LR4 LR4 {{ cr.input_pitch if x0 else cr.window_jump }} ;{% else %}INC LR4 {{ ic }} ;{% endif %}
 {% endmacro %}
 {% macro stream(p,t) %}
 INC LR13 {{ 1 + 2*(t-p-1-(1 if p<4<t else 0)) }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;
 {% endmacro %}
 SET LR4 LR5 ; SET LR13 LR3 ; LD.MULT R0 LR4 {{ cr.in0 }} ; MULT.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ;;
 {% set first = taps[1] if taps[0] == 4 else taps[0] %}
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 {{ 4 + 2*(first if first<4 else first-1) }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {% for t in taps %}
 {% set next = taps[loop.index] if not loop.last else -1 %}
 {% if t == 4 %}
 MULT.RC.VV LR11 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; {% if not loop.first %}{{ stream(loop.previtem,next) }}{% endif %} ;;
 {% else %}
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 {% endif %}
 MULT.RC.VV {{ 'LR12' if t == 4 else 'LR0' }} R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ;
 {% if not loop.last %}
 {{ loc(t,next) }} LD.MULT R0 LR4 {{ cr.in0 }} ;;
 {% if next != 4 and t != 4 %}{{ stream(t,next) }} ;;{% endif %}
 {% else %}
 INC LR8 {{ oc }} ; INC LR5 {{ (1 if x0 else 2)*ic }} ; INC LR6 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ qo }} {{ cr.out0 }} LR8 ;
 {% if loop_label %}BLT.S LR6 LR10 {{ loop_label }} ;{% endif %} ;;
 {% endif %}
 {% endfor %}
{% endmacro %}
direct_chunk:
 SET LR11 CR0 ; SET LR12 CR0 ; SET LR13 LR3 ; LD.MULT R1 LR13 {{ cr.weights }} ;;
 INC LR13 1 ; INC LR11 255 ; INC LR12 255 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ;;
 INC LR13 1 ; INC LR11 1 ; INC LR12 129 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR11 ;;
 INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR12 ; SET LR8 LR2 ; SET LR5 LR2 ;;
 DEC LR8 {{ oc }} ; SET LR10 CR0 ;;
 SET LR7 CR0 ; SET LR6 CR0 ;;
 {{ step('LR10',out0_d3-1) }}
 {{ direct_pixel(1,1,'') }}
direct_top:
 {{ direct_pixel(1,0,'direct_top') }}
direct_next_y:
 INC LR5 {{ ic }} ; INC LR7 1 ; SET LR6 CR0 ;;
direct_left:
 {{ direct_pixel(0,1,'') }}
direct_inner:
 {{ direct_pixel(0,0,'direct_inner') }}
 INC LR7 1 ; ADD LR5 LR5 LR14 ; SET LR6 CR0 ;;
 BLT.S LR7 {{ cr.out0_d2 }} direct_left ;;
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ; SET LR15 CR0 ;;
 INC LR15 {{ oc }} ;;
 BLT.S LR2 LR15 direct_chunk ;;
 HALT ;;
{% elif clip %}
{# Clip once per output row and use five horizontal window shapes. #}
{% macro clipped_x(label,x0,n,interior=false,advance=true) %}
{{ label }}:
 SET LR4 LR9 ; SET LR13 LR11 ; SET LR15 LR12 ; MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ;;
 {% set gap = 11-2*n %}
 {% set offset = 2*x0-gap %}
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; {% if offset > 0 %}INC LR13 {{ offset }} ;{% elif offset < 0 %}DEC LR13 {{ -offset }} ;{% endif %} ;;
{{ label }}_y:
 LD.MULT R0 LR4 {{ cr.in0 }} ;;
 INC LR13 {{ gap }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR14 ;;
 {% for i in range(n) %}
 {% if x0+i != 2 %}
 MULT.RC.VV LR14 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR14 ; {% if loop.last %}ADD LR4 LR4 {{ cr.input_pitch }} ;{% endif %} ;;
 {% endif %}
 MULT.RC.VV LR14 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ;
 {% if loop.last %}{% if x0+i == 2 %}ADD LR4 LR4 {{ cr.window_jump }} ;{% else %}DEC LR4 {{ (n-2)*ic }} ;{% endif %} DEC LR15 1 ; BLT.S CR1 LR15 {{ label }}_y ;;
 {% else %}INC LR4 {{ ic }} ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
 INC LR13 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR14 ;;
 {% endif %}
 {% endfor %}
 INC LR8 {{ oc }} ; {% if advance %}INC LR9 {{ ic }} ;{% endif %} ACTIVATE.QUANTIZE generic {{ ds }} {{ qo }} {{ cr.out0 }} LR8 ; {% if interior %}DEC LR6 1 ; BLT.S CR1 LR6 {{ label }} ;{% endif %} ;;
{% endmacro %}
clip_chunk:
 SET LR13 LR3 ; SET LR14 CR0 ; SET LR5 LR2 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 INC LR13 1 ; INC LR14 255 ; SET LR8 LR2 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ;;
 INC LR14 1 ; DEC LR8 {{ oc }} ; SET LR7 CR0 ;;
clip_row:
 SET LR10 CR0 ; SET LR11 LR3 ; SET LR12 CR0 ;;
 {% for y in range(in1_d2) %}
 {% if not loop.last %}BEQ LR7 LR10 clip_y{{ y }} ; INC LR10 1 ;;{% endif %}
 {% endfor %}
 {% for y in range(in1_d2-1,-1,-1) %}
clip_y{{ y }}:
 {% set first = [0,2-y]|max %}
 {% set end = [5,in1_d2+2-y]|min %}
 INC LR11 {{ 2+9*first }} ; INC LR12 {{ end-first }} ; {% if y>2 %}ADD LR5 LR5 {{ cr.input_pitch }} ;{% endif %} ;;
 {% if y>2 %}INC LR5 {{ ic }} ;;{% endif %}
 {% if y != 0 %}BEQ CR0 CR0 clip_pixels ;;{% endif %}
 {% endfor %}
clip_pixels:
 SET LR9 LR5 ; SET LR6 CR0 ;;
 INC LR6 {{ in1_d3-4 }} ;;
 {{ clipped_x('clip_first',2,3,advance=false) }}
 {{ clipped_x('clip_second',1,4,advance=false) }}
 {{ clipped_x('clip_center',0,5,interior=true) }}
 {{ clipped_x('clip_penultimate',0,4) }}
 {{ clipped_x('clip_last',0,3) }}
 INC LR7 1 ;;
 BLT.S LR7 {{ cr.out0_d2 }} clip_row ;;
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ; SET LR15 CR0 ;;
 INC LR15 {{ oc }} ;;
 BLT.S LR2 LR15 clip_chunk ;;
 HALT ;;
{% else %}
 stage_plane:
 SET LR9 CR0 ; SET LR10 LR2 ; SET LR7 CR0 ;;
 DEC LR9 1 ; SET LR11 CR0 ;;
 {{ step('LR11',in1_d3*pc-2) }}
 {{ zeros('top',(wp+1)*padding*pc) }}
 SET LR12 CR0 ;;
 {{ step('LR12',in1_d2) }}
copy_y:
 SET LR6 CR0 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% if in1_d3*pc > 1 %}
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
 DEC LR8 {{ oc }} ; DEC LR5 1 ;;
 {{ step('LR10',out0_d3-1) }}
pixel:
 SET LR4 LR5 ; SET LR13 LR3 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ;;
{% if dw %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ;;
 LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ;;
{% macro depth_tap(t,last) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; {% if wide or not last %}LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;{% endif %} {% if not last and (t+1) % kw == 0 %}ADD LR4 LR4 {{ cr.window_jump }} ;{% endif %} ;;
 {% if wide %}MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; {% if not last %}LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;{% endif %} ;;{% endif %}
 {% if not last %}LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ;;{% endif %}
{% endmacro %}
{% for t in range(kh*kw) %}{{ depth_tap(t,loop.last) }}{% endfor %}
{% else %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; INC LR13 1 ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; SET LR9 CR0 ; SET LR12 CR0 ;;
 INC LR12 {{ kh }} ;;
 kernel_y:
{% if skip_border %}
 {# A missing tap advances both streams without loading zeros or weights. #}
 ADD LR14 LR7 LR9 ; SET LR15 {{ cr.out0_d2 }} ;;
 INC LR15 1 ; BEQ LR14 CR0 skip_y ;;
 BEQ LR14 LR15 skip_y ;;
{% endif %}
{% macro dense_tap(x,c,start,lanes,single) %}
  {% if not single %}
  SET LR14 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ;;
  {% if start %} INC LR14 {{ start }} ;; {% endif %}
  DEC LR14 1 ; INC LR15 {{ start+lanes }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
  LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ;;
  {% if lanes > 1 %}
  DEC LR15 2 ;;
scalar_{{ x }}_{{ c }}_dual:
  MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR14 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
  MULT.RC.VE LR1 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR1 ; INC LR13 1 ; BLT.S LR14 LR15 scalar_{{ x }}_{{ c }}_dual ;;
  {% endif %}
  MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR14 1 ; INC LR13 1 ;;
  MULT.RC.VE LR1 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ;;
  {% else %}
  SET LR14 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ;;
  {% if start %} INC LR14 {{ start }} ;; {% endif %}
  DEC LR14 1 ; INC LR15 {{ start+lanes }} ; DEC LR13 1 ;;
  DEC LR15 3 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
  {% if lanes > 1 %}
scalar_{{ x }}_{{ c }}_single:
  MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; INC LR14 1 ; BLT.S LR14 LR15 scalar_{{ x }}_{{ c }}_single ;;
  {% endif %}
  MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; INC LR14 1 ;;
  {% endif %}
{% endmacro %}
 {% for x in range(kw) %}
 {% if skip_border and x == 2 %}BEQ LR6 LR10 skip_right ;;{% endif %}
 {% if skip_border and x == 0 %}BEQ LR6 CR0 skip_left ;;{% endif %}
 {% for c in range(ic) %}
{% set n = [128,cin-128*c]|min %}
{% set s = n %}
   {% if s == 0 %}
{{ dense_tap(x,c,0,n,false) }}
   {% elif s == n %}
{{ dense_tap(x,c,0,n,true) }}
   {% else %}
  {% if x == 0 or in1_d2*in1_d3 >= 512 %}
{{ dense_tap(x,c,0,s,true) }} DEC LR4 1 ;;
{{ dense_tap(x,c,s,n-s,false) }}
{% else %}
{{ dense_tap(x,c,0,n-s,false) }} DEC LR4 1 ;;
{{ dense_tap(x,c,n-s,s,true) }}
{% endif %}
   {% endif %}
 {% endfor %}
 {% if skip_border and x == 0 %} after_left: {% endif %}
 {% endfor %}
 {% if skip_border %} after_right: {% endif %}
 ADD LR4 LR4 {{ cr.window_jump }} ; INC LR9 1 ;;
 BLT.S LR9 LR12 kernel_y ;;
 {% endif %}
 store_pixel:
 {% if balanced %}
 {# Preserve the accumulator through the rescale using a high row and its residual. #}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ qw }} {{ cr.epilogue }} LR0 ; LD.MULT R0 LR13 {{ cr.weights }} ; SET LR14 CR1 ;;
 LD.MULT.CYCLIC LR0 {{ cr.epilogue }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ qw }} {{ cr.epilogue }} LR14 ;;
 LD.MULT.CYCLIC LR14 {{ cr.epilogue }} LR1 ; MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; INC LR13 1 ;;
 MULT.RC.VV LR1 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT R1 LR13 {{ cr.weights }} ;;
 MULT.RC.VV LR0 R1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ;;
 MULT.RC.VV LR1 R1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ;
 {% endif %}
  ACTIVATE.QUANTIZE generic {{ ds }} {{ qo }} {{ cr.out0 }} LR8 ; INC LR8 {{ oc }} ; INC LR5 {{ stride*pc }} ; INC LR6 1 ; BLT.S LR6 LR10 pixel ;;
 INC LR7 1 ; SET LR6 CR0 ;;
 {{ step('LR5',stride*(wp-out0_d3)*pc) }}
 BLT.S LR7 {{ cr.out0_d2 }} pixel ;;
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ; SET LR15 CR0 ;;
 INC LR15 {{ oc }} ;;
 BLT.S LR2 LR15 {{ 'stage_plane' if dw else 'output_chunk' }} ;;
 HALT ;;
{% if skip_border %}
 skip_left:
 INC LR4 {{ ic }} ;;
 {{ step('LR13',tap_rows) }}
 BEQ CR0 CR0 after_left ;;
 skip_right:
 INC LR4 {{ ic }} ;;
 {{ step('LR13',tap_rows) }}
 BEQ CR0 CR0 after_right ;;
 skip_y:
 {{ step('LR4',wp*pc) }}
 {{ step('LR13',kw*tap_rows) }}
 INC LR9 1 ;;
 BLT.S LR9 LR12 kernel_y ;;
 BEQ CR0 CR0 store_pixel ;;
{% endif %}
{% endif %}
