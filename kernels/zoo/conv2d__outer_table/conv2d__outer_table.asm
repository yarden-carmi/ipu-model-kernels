{% set dw = groups == cin == cout %}
{% set ic = (in0_d1 + 127)//128 %}
{% set oc = (out0_d1 + 127)//128 %}
{% set pc = 1 if dw else ic %}
{% set wp = w + 2*padding %}
{% set ow = (wp-kw)//stride+1 %}
{% set line = not dw and h == kh == 1 %}
{% set tail = cout % 128 %}
{% set direct = not dw and kh == 3 and kw == 3 and stride == 1 and padding == 1 and w >= 3 %}
{% set ds = cr.ds128 ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qw = cr.qf_weights ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro step(r,n) %}
{% for k in range(0,n,255) %}
 INC {{ r }} {{ [255,n-k]|min }} ;;
{% endfor %}
{% endmacro %}
{% macro reduce_tap(x,c) %}
 LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; SET LR14 CR0 ;;
 DEC LR14 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 {% if tail > 1 %}
 SET LR15 CR0 ;;
 {% if tail > 2 %}INC LR15 {{ tail - 3 }} ;;{% else %}DEC LR15 1 ;;{% endif %}
 reduce_{{ x }}_{{ c }}:
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; AGG.SUM LR14 {{ ds }} ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; INC LR14 1 ; BLT.S LR14 LR15 reduce_{{ x }}_{{ c }} ;;
 {% endif %}
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; AGG.SUM LR14 {{ ds }} ; INC LR13 1 ; INC LR14 1 ;;
{% endmacro %}
{% macro dense_tap(x,c,lanes) %}
 {% if lanes <= 32 %}
 SET LR14 CR0 ; LD.MULT R0 LR4 {{ cr.in0 if direct or line else cr.pad }} ; INC LR4 1 ; DEC LR13 1 ;;
 DEC LR14 1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 {% for i in range(lanes-1) %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; INC LR14 1 ;;
 {% endfor %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; INC LR14 1 ;;
 {% else %}
 SET LR14 CR0 ; SET LR15 CR0 ; LD.MULT R0 LR4 {{ cr.in0 if direct or line else cr.pad }} ; INC LR4 1 ;;
 DEC LR14 1 ; INC LR15 {{ lanes }} ; DEC LR13 1 ;;
 DEC LR15 3 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 {% if lanes > 1 %}
scalar_{{ x }}_{{ c }}:
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; INC LR14 1 ; BLT.S LR14 LR15 scalar_{{ x }}_{{ c }} ;;
 {% endif %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; INC LR14 1 ;;
 {% endif %}
{% endmacro %}
{% macro dense_pair(x,c,lanes) %}
 SET LR14 CR0 ; SET LR15 LR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
 DEC LR14 1 ; INC LR15 {{ lanes - 3 }} ; LD.MULT R1 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
 DEC LR13 1 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 pair_{{ x }}_{{ c }}:
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; INC LR14 1 ; BLT.S LR14 LR15 pair_{{ x }}_{{ c }} ;;
 MULT.RC.VE LR0 LR14 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; INC LR13 1 ; INC LR14 1 ;;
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
 {# Keep the GELU lower clamp resident across pixels and output chunks. #}
 INC LR3 1 ; LD.MULT.CYCLIC LR15 {{ cr.weights }} LR1 ;;
{% if not direct and not line %}
stage_plane:
 SET LR9 CR0 ; SET LR10 LR2 ; SET LR7 CR0 ;;
 DEC LR9 1 ; SET LR11 CR0 ;;
 {{ step('LR11',w*pc-2) }}
 {{ zeros('top',(wp+1)*padding*pc) }}
 SET LR12 CR0 ;;
 {{ step('LR12',h) }}
copy_y:
 SET LR6 CR0 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% if w*pc > 1 %}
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
{% if line %}
 SET LR11 CR0 ;;
 {% if padding %}DEC LR11 {{ padding }} ; DEC LR5 {{ padding*ic }} ;;{% endif %}
{% elif direct %}
 {# LR5 is one row before the untrimmed window origin. #}
 {% for k in range(0,(w+1)*ic,255) %}
 DEC LR5 {{ [255,(w+1)*ic-k]|min }} ;;
 {% endfor %}
{% endif %}
 {{ step('LR10',ow-1) }}
{% if line %}
 {# Bias is invariant across the whole output chunk: keep both parts resident. #}
 SET LR13 LR3 ; ADD LR15 LR1 LR1 ;;
 DEC LR13 1 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR15 ; INC LR13 1 ;;
 ADD LR15 LR15 LR1 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR15 ; INC LR13 1 ;;
{% endif %}
pixel:
 {# Slot 0 streams weights; slot 2 holds the low part of the bias. #}
{% if line %}
 SET LR4 LR5 ; SET LR13 LR3 ; ADD LR15 LR1 LR1 ;;
 INC LR13 2 ; MULT.RC.VE LR15 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ;;
 ADD LR15 LR15 LR1 ;;
{% else %}
 SET LR4 LR5 ; SET LR13 LR3 ; ADD LR15 LR1 LR1 ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ;;
 LD.MULT.CYCLIC LR13 {{ cr.weights }} LR15 ; INC LR13 1 ;;
{% endif %}
{% if dw %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;
 MULT.RC.VE LR15 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ;;
 LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ;;
{% macro depth_tap(t,last) %}
 {% if t < 5 or stride == 2 %}
 {% if not last and (t+1) % kw == 0 %}ADD LR4 LR4 {{ cr.window_jump }} ;;{% endif %}
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; {% if not last %}LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ; INC LR13 1 ;{% endif %} ;;
 {% if not last %}LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;{% endif %}
 {% else %}
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ; {% if not last and (t+1) % kw == 0 %}ADD LR4 LR4 {{ cr.window_jump }} ;{% endif %} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; {% if not last %}LD.MULT R0 LR4 {{ cr.pad }} ; INC LR4 1 ;{% endif %} ;;
 {% if not last %}LD.MULT.CYCLIC LR13 {{ cr.weights }} LR0 ; INC LR13 1 ;;{% endif %}
 {% endif %}
{% endmacro %}
{% for t in range(kh*kw) %}{{ depth_tap(t,loop.last) }}{% endfor %}
{% else %}
 {% if not line %}MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD.FIRST ; INC LR13 1 ;;{% endif %}
 {% if line %}
 MULT.RC.VE LR15 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; SET LR9 LR11 ;;
 {% for x in range(kw) %}
 {% if not (x == padding and kw >= 2*padding+1) %}
 BLT.S LR9 CR0 line_skip{{ x }} ;;
 BGE.S LR9 {{ cr.window_jump }} line_skip{{ x }} ;;
 {% endif %}
 {% for c in range(0,ic,2) %}
 {% if c+1 < ic and cin-128*c >= 131 %}
 {{ dense_pair(x,c,[128,cin-128*(c+1)]|min) }}
 {% else %}
 {{ dense_tap(x,c,[128,cin-128*c]|min) }}
 {% if c+1 < ic %}{{ dense_tap(x,c+1,cin-128*(c+1)) }}{% endif %}
 {% endif %}
 {% endfor %}
 {% if not (x == padding and kw >= 2*padding+1) %}
 B line_end{{ x }} ;;
 line_skip{{ x }}:
 INC LR4 {{ ic }} ;;
 {{ step('LR13',cin) }}
 line_end{{ x }}:
 {% endif %}
 {% if not loop.last %}
 INC LR9 1 ;;
 {% else %}
 INC LR11 {{ stride }} ;;
 {% endif %}
 {% endfor %}
{% elif direct %}
 {% if 0 < cout % 128 <= 32 %}
  SET LR15 CR0 ;;
  INC LR15 {{ oc - 1 }} ;;
   BNE LR2 LR15 dense_regular ;;
    {% if cin > 256 %}
    BNE LR7 CR0 tail_select ;;
    BEQ LR6 CR0 dense_regular ;;
 tail_select:
    {% endif %}
   MULT.RC.VE LR15 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; SET LR9 LR7 ; SET LR12 LR7 ;;
  DEC LR9 1 ; INC LR12 1 ; SET LR13 {{ cr.tail_base }} ;;
  DEC LR13 1 ;;
tail_y:
  BLT.S LR9 CR0 tail_skip_y ;;
   BGE.S LR9 {{ cr.oh }} tail_skip_y ;;
  {% for x in range(3) %}
  {% if x != 1 %}
  BNE LR6 {{ 'CR0' if x == 0 else 'LR10' }} tail_x{{ x }} ;;
  INC LR4 {{ ic }} ; INC LR13 {{ ic * (cout % 128) }} ;;
  B tail_end{{ x }} ;;
tail_x{{ x }}:
  {% endif %}
  {% for c in range(ic) %}
   {{ reduce_tap(x,c) }}
  {% endfor %}
  {% if x != 1 %}tail_end{{ x }}:{% endif %}
  {% endfor %}
   {{ step('LR4',(w-3)*ic) }}
  B tail_next_y ;;
tail_skip_y:
   {{ step('LR4',w*ic) }}
  {{ step('LR13',3*ic*(cout % 128)) }}
tail_next_y:
  INC LR9 1 ; BLT.S LR9 LR12 tail_y ;;
  B dense_finish ;;
dense_regular:
 {% endif %}
  {# Skip out-of-bounds taps without touching input memory or changing weight order. #}
  MULT.RC.VE LR15 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; SET LR9 LR7 ; SET LR12 LR7 ;;
 DEC LR9 1 ; INC LR12 1 ;;
direct_y:
 BLT.S LR9 CR0 skip_y ;;
 BGE.S LR9 {{ cr.oh }} skip_y ;;
 {% for x in range(3) %}
 {% if x != 1 %}
 BNE LR6 {{ 'CR0' if x == 0 else 'LR10' }} valid_x{{ x }} ;;
 INC LR4 {{ ic }} ; INC LR13 {{ [255,cin]|min }} ;;
 {{ step('LR13',[0,cin-255]|max) }}
 B end_x{{ x }} ;;
valid_x{{ x }}:
 {% endif %}
   {% for c in range(0,ic,2) %}
   {% if c+1 < ic and cin-128*c >= 131 %}
   {{ dense_pair(x,c,[128,cin-128*(c+1)]|min) }}
   {% else %}
   {{ dense_tap(x,c,[128,cin-128*c]|min) }}
   {% if c+1 < ic %}{{ dense_tap(x,c+1,cin-128*(c+1)) }}{% endif %}
   {% endif %}
 {% endfor %}
 {% if x != 1 %}
end_x{{ x }}:
 {% endif %}
 {% endfor %}
  {{ step('LR4',(w-3)*ic) }}
 B next_y ;;
skip_y:
  {{ step('LR4',w*ic) }}
 {{ step('LR13',3*cin) }}
next_y:
 INC LR9 1 ; BLT.S LR9 LR12 direct_y ;;
{% else %}
  MULT.RC.VE LR15 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.ADD ; SET LR9 CR0 ; SET LR12 CR0 ;;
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
  MULT.RC.VE LR1 CR1 0 LR0 {{ ds }} {{ qw }} ; ACC.MAX ;;
 ACTIVATE.QUANTIZE generic {{ ds }} {{ qo }} {{ cr.out0 }} LR8 ; INC LR8 {{ oc }} ; INC LR5 {{ stride*pc }} ; INC LR6 1 ; BLT.S LR6 LR10 pixel ;;
 INC LR7 1 ; SET LR6 CR0 ;;
 {% if not direct and not line %}{{ step('LR5',stride*(wp-ow)*pc) }}{% endif %}
 BLT.S LR7 {{ cr.oh }} pixel ;;
 INC LR2 1 ; ADD LR3 LR3 {{ cr.weight_block }} ; SET LR15 CR0 ;;
 INC LR15 {{ oc }} ;;
 BLT.S LR2 LR15 {{ 'stage_plane' if dw else 'output_chunk' }} ;;
 HALT ;;
