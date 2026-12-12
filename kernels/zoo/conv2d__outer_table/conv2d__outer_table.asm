{% set dw = groups == cin == cout %}
{% set ic = (in0_d1 + 127)//128 %}
{% set oc = (out0_d1 + 127)//128 %}
{% set pc = 1 if dw else ic %}
{% set wp = w + 2*padding %}
{% set ow = (wp-kw)//stride+1 %}
{% set oh = (h+2*padding-kh)//stride+1 %}
{% set left = (padding+stride-1)//stride %}
{% set end = (w+padding-kw)//stride+1 %}
{% set dw_inplace = dw and w >= kw and h >= kh and left < end <= ow and w*ic <= 255 %}
{% set line = not dw and h == kh == 1 %}
{% set tail = cout % 128 %}
{% set compact_dw = stride == 1 and h > 7 and ic > 1 and 0 < tail <= 32 %}
{% set packed_tail = dw_inplace and compact_dw and tail == 16 and kh == kw == 5 and padding == 2 %}
{% set direct = not dw and kh == 3 and kw == 3 and stride == 1 and padding == 1 and w >= 3 %}
{% set ds = cr.ds128 ~ '.L' %}
{% set qw_ds = ds %}
{% set split_dense = not dw and groups == 1 and cin <= 3 and kh*kw <= 9 and padding == 0 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qw = cr.qf_weights ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro step(r,n) %}
{% for k in range(0,n,255) %}
 INC {{ r }} {{ [255,n-k]|min }} ;;
{% endfor %}
{% endmacro %}
{# The final 16 channels use four resident coefficient rows, with eight
   16-lane vectors per slot. Stream one input ahead; just the first 16
   accumulated lanes are stored. LR11 and LR12 describe the clipped y span. #}
{% macro resident_pixel(tag, lo, hi, repeat=false) %}
resident_pixel_{{tag}}:
 MULT.RC.VE LR2 CR1 0 LR0 {{ds}} {{qw}} ; ACC.ADD.FIRST ; SET LR4 LR5 ; SET LR13 LR11 ; SET LR9 CR0 ;;
 MULT.RC.VE LR3 CR1 0 LR0 {{ds}} {{qw}} ; ACC.ADD ; INC LR8 {{oc}} ; DEC LR13 {{16*(kw-hi+1)}} ; {% if lo %}INC LR4 {{lo*ic}} ;{% endif %} ;;
resident_row_{{tag}}:
 LD.MULT R0 LR4 {{cr.in0}} ; INC LR4 {{ic}} ; {% if kw-hi+lo %}INC LR13 {{16*(kw-hi+lo)}} ;{% endif %} ;;
 {% for x in range(lo,hi) %}
 MULT.RC.VV LR13 R0 0 LR0 {{ds}} {{qw}} ; ACC.ADD ;
 INC LR13 16 ;
 {% if not loop.last %}LD.MULT R0 LR4 {{cr.in0}} ; INC LR4 {{ic}} ;
 {% else %}INC LR4 {{(w-hi+lo)*ic}} ; INC LR9 1 ; BLT.S LR9 LR12 resident_row_{{tag}} ;{% endif %} ;;
 {% endfor %}
 MULT.RC.VE LR1 CR1 0 LR0 {{ds}} {{qw}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{cr.ds128}}.H {{qo}} {{cr.out0}} LR8 ; INC LR5 {{ic}} ; {% if repeat %}INC LR6 1 ; BLT.S LR6 LR10 resident_pixel_{{tag}} ;{% endif %} ;;
{% endmacro %}
{# Each horizontal edge has a fixed subset of taps. The middle shares one
   loop; only vertical edges need a bounds check inside the pixel body.
   Pipeline the first coefficient and vertical guard of the next row
   through the last multiply. Only the input load must wait for the guard. #}
{% macro row_guard(tag,y) %}
{% if y < padding %}BLT.S LR9 CR0 dw_skip_{{tag}}_{{y}} ;
{% elif (oh-1)*stride-padding+y >= h %}BGE.S LR9 {{cr.dw_height}} dw_skip_{{tag}}_{{y}} ;{% endif %}
{% endmacro %}
{% macro clipped_pixel(tag, lo, hi, repeat=false) %}
 {% set single = kh*kw if compact_dw else 25 if stride == 2 and h != 14 else 0 if h == 7 else 5 if stride == 2 else 15 %}
dw_pixel_{{tag}}:
 MULT.RC.VE LR11 CR1 0 LR0 {{qw_ds}} {{qw}} ; ACC.ADD.FIRST ; SET LR4 LR5 ; INC LR13 {{1+2*lo}} ; SET LR9 LR14 ;;
 MULT.RC.VE LR12 CR1 0 LR0 {{qw_ds}} {{qw}} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ; INC LR13 1 ; {% if lo %}INC LR4 {{lo*ic}} ;{% endif %} {{row_guard(tag,0)}} ;;
 {% for y in range(kh) %}
 dw_row_{{tag}}_{{y}}:
 LD.MULT R0 LR4 {{cr.in0}} ; INC LR4 {{ic}} ; INC LR9 1 ;;
 {% for x in range(lo,hi) %}
 {% set gap = 2*(kw-hi+lo) if loop.last else 0 %}
 {% if not loop.first %}LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ; INC LR13 1 ;;{% endif %}
 {% set one = y*kw+x < single and not (compact_dw and x == padding and y in (0, kh//2, kh-1)) %}
 {% if one %}
    MULT.RC.VV LR0 R0 0 LR0 {{qw_ds}} {{qw}} ; ACC.ADD ;
    {% if not loop.last %}LD.MULT R0 LR4 {{cr.in0}} ; INC LR4 {{ic}} ; INC LR13 1 ;
    {% endif %}
 {% else %}
    MULT.RC.VV LR0 R0 0 LR0 {{qw_ds}} {{qw}} ; ACC.ADD ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ; INC LR13 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{qw_ds}} {{qw}} ; ACC.ADD ;
    {% if not loop.last %}LD.MULT R0 LR4 {{cr.in0}} ; INC LR4 {{ic}} ;
    {% endif %}
 {% endif %}
 {% if loop.last %}
 {% if y+1 == kh %}SET LR13 LR3 ;{% elif w > hi-lo %}INC LR4 {{(w-hi+lo)*ic}} ;{% endif %}
 {% if y+1 < kh %}INC LR13 {{1+gap+(1 if one else 0)}} ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ; {{row_guard(tag,y+1)}}{% endif %}
 {% endif %} ;;
 {% endfor %}
 {% if y+1 == kh %}dw_next_{{tag}}_{{y}}:{% endif %}
 {% endfor %}
 MULT.RC.VE LR1 CR1 0 LR0 {{qw_ds}} {{qw}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{qw_ds}} {{qo}} {{cr.out0}} LR8 ; INC LR8 {{oc}} ; INC LR5 {{stride*ic}} ; {% if repeat %}INC LR6 1 ; BLT.S LR6 LR10 dw_pixel_{{tag}} ;{% endif %} ;;
{% endmacro %}
{% macro clipped_skips(tag) %}
 {% for y in range(kh) %}
 {% if y < padding or (oh-1)*stride-padding+y >= h %}
 dw_skip_{{tag}}_{{y}}:
   {% if y+1 == kh %}SET LR13 LR3 ; B dw_next_{{tag}}_{{y}} ;{% else %}INC LR4 {{w*ic}} ; INC LR13 {{2*kw}} ; INC LR9 1 ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;{% endif %} ;;
  {% if y+1 < kh %}
  {% if y+1 < padding or (oh-1)*stride-padding+y+1 >= h %}{{row_guard(tag,y+1)}} ;;{% endif %}
  B dw_row_{{tag}}_{{y+1}} ;;
  {% endif %}
 {% endif %}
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
 {% if split_dense %}
 LD.MULT R0 LR4 {{cr.in0}} ; INC LR4 1 ; SET LR14 CR0 ;;
 DEC LR14 1 ;;
 LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 {% for i in range(lanes) %}
 MULT.RC.VE LR0 LR14 0 LR0 {{ds}} {{qw}} ; ACC.ADD ; INC LR14 1 ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 LR14 0 LR0 {{ds}} {{qw}} ; ACC.ADD ; INC LR13 1 ; {% if not loop.last %}LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;{% endif %} ;;
 {% endfor %}
 {% else %}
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
{% if dw_inplace %}
 SET LR15 CR0 ;;
 INC LR15 255 ;;
 INC LR15 73 ;;
 BGE.S {{cr.qf_weights}}.L LR15 dw_precise ;;
 ADD LR11 LR1 LR1 ; ADD LR12 LR1 LR1 ; SET LR10 CR0 ;;
 ADD LR12 LR12 LR1 ;;
 {{ step('LR10',end-left-1) }}
dw_chunk:
 SET LR5 LR2 ; SET LR7 CR0 ; SET LR8 LR2 ;;
 SET LR13 LR3 ; DEC LR8 {{oc}} ; SET LR14 CR0 ;;
 {% for k in range(0,((w+1)*padding+1)*ic,255) %}
 DEC LR5 {{ [255,((w+1)*padding+1)*ic-k]|min }} ;;
 {% endfor %}
 DEC LR13 1 ;;
 LD.MULT.CYCLIC LR13 {{cr.weights}} LR11 ; INC LR13 1 ;;
 LD.MULT.CYCLIC LR13 {{cr.weights}} LR12 ; INC LR13 1 ;;
 {% if padding %}DEC LR14 {{padding}} ;;{% endif %}
dw_y:
 SET LR6 CR0 ; SET LR13 LR3 ;;
 {% for x in range(left) %}{{ clipped_pixel('l' ~ x,padding-x*stride,kw) }}{% endfor %}
 {{ clipped_pixel('mid',0,kw,true) }}
 {% for x in range(end,ow) %}{{ clipped_pixel('r' ~ x,0,w+padding-x*stride) }}{% endfor %}
 {{ step('LR5',stride*(w-ow)*ic) }}
 INC LR7 1 ; INC LR14 {{stride}} ;;
 BLT.S LR7 {{cr.oh}} dw_y ;;
 INC LR2 1 ; ADD LR3 LR3 {{cr.weight_block}} ; SET LR15 CR0 ;;
 INC LR15 {{oc}} ;;
 {% if packed_tail %}DEC LR15 1 ;;{% endif %}
 BLT.S LR2 LR15 dw_chunk ;;
 {% if packed_tail %}
 {# The packed rows follow both precision tables and their sentinel. #}
 {{step('LR3',(oc-1)*(2+2*kh*kw)+12*oc*(1+kh*kw))}}
 SET LR14 LR2 ; SET LR7 CR0 ; SET LR15 CR0 ;;
 DEC LR14 {{(padding+1)*ic}} ; SET LR8 LR2 ; SET LR12 CR0 ;;
 DEC LR8 {{oc}} ; INC LR12 2 ; INC LR15 {{h-2}} ;;
 LD.MULT.CYCLIC LR3 {{cr.weights}} LR0 ; INC LR3 1 ;;
 LD.MULT.CYCLIC LR3 {{cr.weights}} LR1 ; INC LR3 1 ; ADD LR11 LR1 LR1 ;;
 LD.MULT.CYCLIC LR3 {{cr.weights}} LR11 ; INC LR3 1 ; ADD LR2 LR11 LR1 ;;
 LD.MULT.CYCLIC LR3 {{cr.weights}} LR2 ; INC LR3 1 ; SET LR11 CR0 ;;
 INC LR2 16 ; INC LR11 160 ; SET LR3 LR2 ;;
 INC LR3 48 ; SET LR1 LR2 ;;
 INC LR1 16 ;;
 resident_y:
 SET LR5 LR14 ; SET LR6 CR0 ;;
 {% for x in range(left) %}{{ resident_pixel('l' ~ x,padding-x,kw) }}{% endfor %}
 {{ resident_pixel('mid',0,kw,true) }}
 {% for x in range(end,ow) %}{{ resident_pixel('r' ~ x,0,w+padding-x) }}{% endfor %}
 INC LR7 1 ; BLT.S CR0 LR11 resident_top ;;
 {{step('LR14',w*ic)}}
 BLT.S LR7 LR15 resident_y ;;
 DEC LR12 1 ; BLT.S LR7 {{cr.oh}} resident_y ;;
 HALT ;;
 resident_top:
 DEC LR11 80 ; INC LR12 1 ; B resident_y ;;
 {% endif %}
 HALT ;;
 {% for x in range(left) %}{{ clipped_skips('l' ~ x) }}{% endfor %}
 {{ clipped_skips('mid') }}
 {% for x in range(end,ow) %}{{ clipped_skips('r' ~ x) }}{% endfor %}
 {# The narrow-mantissa formats use six residual digits per coefficient.
    Keep this less frequent path compact with a shared digit loop. #}
dw_precise:
 {{step('LR3',oc*(2+2*kh*kw))}}
 INC LR15 32 ;;
 BLT.S {{cr.qf_weights}}.L LR15 dw_precise_setup ;;
 {{step('LR3',6*oc*(1+kh*kw))}}
dw_precise_setup:
 SET LR15 CR0 ;;
 INC LR15 4 ;;
dw_precise_chunk:
 SET LR5 LR2 ; SET LR8 LR2 ; SET LR7 CR0 ;;
 DEC LR8 {{oc}} ; DEC LR5 {{ic}} ;;
 {% for k in range(0,(w+1)*padding*ic,255) %}
 DEC LR5 {{[255,(w+1)*padding*ic-k]|min}} ;;
 {% endfor %}
dw_precise_y:
 SET LR6 CR0 ;;
dw_precise_pixel:
 SET LR13 LR3 ; SET LR4 LR5 ; SET LR9 LR7 ;;
 LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qw}} ; ACC.ADD.FIRST ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ; SET LR14 CR0 ;;
dw_precise_bias:
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qw}} ; ACC.ADD ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ; INC LR14 1 ; BLT.S LR14 LR15 dw_precise_bias ;;
 {% if padding %}DEC LR9 {{padding}} ;{% endif %} SET LR11 CR0 ;;
dw_precise_ky:
 SET LR10 LR6 ; SET LR12 CR0 ;;
 {% if padding %}DEC LR10 {{padding}} ;;{% endif %}
 BLT.S LR9 CR0 dw_precise_skip_y ;;
 BGE.S LR9 {{cr.dw_height}} dw_precise_skip_y ;;
dw_precise_kx:
 BLT.S LR10 CR0 dw_precise_skip_x ;;
 SET LR14 CR0 ;;
 INC LR14 {{w}} ;;
 BGE.S LR10 LR14 dw_precise_skip_x ;;
 LD.MULT R0 LR4 {{cr.in0}} ; INC LR4 {{ic}} ; SET LR14 CR0 ;;
 DEC LR14 1 ;;
dw_precise_digit:
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qw}} ; ACC.ADD ; INC LR13 1 ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ; INC LR14 1 ; BLT.S LR14 LR15 dw_precise_digit ;;
 B dw_precise_next_x ;;
dw_precise_skip_x:
 INC LR4 {{ic}} ; INC LR13 6 ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
dw_precise_next_x:
 INC LR10 1 ; INC LR12 1 ;;
 SET LR14 CR0 ;;
 INC LR14 {{kw}} ;;
 BLT.S LR12 LR14 dw_precise_kx ;;
 {% if w > kw %}INC LR4 {{(w-kw)*ic}} ;;{% endif %}
 B dw_precise_next_y ;;
dw_precise_skip_y:
 INC LR4 {{w*ic}} ; INC LR13 {{6*kw}} ; LD.MULT.CYCLIC LR13 {{cr.weights}} LR0 ;;
dw_precise_next_y:
 INC LR9 1 ; INC LR11 1 ; SET LR14 CR0 ;;
 INC LR14 {{kh}} ;;
 BLT.S LR11 LR14 dw_precise_ky ;;
 MULT.RC.VE LR1 CR1 0 LR0 {{ds}} {{qw}} ; ACC.MAX ; ACTIVATE.QUANTIZE generic {{ds}} {{qo}} {{cr.out0}} LR8 ; INC LR8 {{oc}} ; INC LR5 {{stride*ic}} ; INC LR6 {{stride}} ;;
 SET LR14 CR0 ;;
 {{step('LR14',ow*stride)}}
 BLT.S LR6 LR14 dw_precise_pixel ;;
 {{step('LR5',stride*(w-ow)*ic)}}
 INC LR7 {{stride}} ; SET LR14 CR0 ;;
 {{step('LR14',oh*stride)}}
 BLT.S LR7 LR14 dw_precise_y ;;
 INC LR2 1 ; SET LR14 CR0 ;;
 {{step('LR3',6*(1+kh*kw))}}
 INC LR14 {{oc}} ;;
 BLT.S LR2 LR14 dw_precise_chunk ;;
 HALT ;;
{% else %}
{% if not direct and not line and not split_dense %}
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
  {% if t < (25 if stride == 2 and h != 14 else 0 if h == 7 else 5 if stride == 2 else 15) %}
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
{% endif %}
