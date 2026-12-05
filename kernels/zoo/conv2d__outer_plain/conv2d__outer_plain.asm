{% set ib = (in0_d1 + 127) // 128 %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% macro value(reg, n) %}
 SET {{reg}} CR0 ;;
 {% set sign = 'INC' if n >= 0 else 'DEC' %}
 {% set mag = n|abs %}
 {% if mag > 255 %}
   {% for bit in range(24, 0, -1) %}
     {% if 128 <= mag // (2 ** bit) <= 255 %}
       {{sign}} {{reg}} {{mag // (2 ** bit)}} ;;
       {% for i in range(bit - 1, -1, -1) %}
         ADD {{reg}} {{reg}} {{reg}} ;;
         {% if (mag // (2 ** i)) % 2 %}{{sign}} {{reg}} 1 ;;{% endif %}
       {% endfor %}
     {% endif %}
   {% endfor %}
 {% elif mag %}{{sign}} {{reg}} {{mag}} ;;{% endif %}
{% endmacro %}
{% set width = in0_d3 %}
{% set fast = kh == 3 and kw == 3 and padding == 1 and stride == 1 and in0_d1 <= 72 and in0_d1 % 8 == 0 and width in [16,32,64,128] and in0_d2 * width % 128 == 0 %}
{% if fast %}
{% set packed = {16: cr.full ~ '.H', 32: cr.pitch ~ '.H', 64: cr.transpose_ds ~ '.H', 128: ds}[width] %}
{% set s = cr.spatial_tiles %}

{# Transpose 8x8 microtiles, then join 16 of them into one spatial vector.
   LRD0/2 are the gather/scatter maps. Loads feed the following word. #}
{% macro transpose_block(n, ptr, base, step) %}
 LD.MULT R0 {{ptr}} {{base}} ;;
 {% for i in range(n) %}
 MULT.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.RESHAPE LRD0 LRD2 0{% if i %} ; ADDBI LRD2 {{step}}{% endif %}{% if not loop.last %} ; INC {{ptr}} 1 ; LD.MULT R0 {{ptr}} {{base}}{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro halo(tag, count) %}
 SET LR8 LR9 ; MULT.VE LR15 CR0 0 LR15 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
 INC LR8 {{count - 1}} ;;
 {{tag}}:
 INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{s}} LR9 ; BLT.S LR9 LR8 {{tag}} ;;
{% endmacro %}
 SET LR15 CR0 ; SET LR9 CR0 ; SET LR4 CR0 ;;
 INC LR9 15 ;;
 {{halo('top_halo', in0_d1)}}
 SET LR12 {{cr.lanes_lo}} ; SET LR13 {{cr.lanes_hi}} ;;
 {% for i in range(3) %}ADD LR12 LR12 LR12 ; ADD LR13 LR13 LR13 ;;{% endfor %}
 transpose_tile:
 SET LR14 CR0 ; SET LR7 CR0 ;;
 {% if in0_d1 > 8 %}INC LR7 {{in0_d1-8}} ;;{% endif %}
 transpose_group:
 SET LR0 {{cr.lanes_lo}} ; SET LR1 {{cr.lanes_hi}} ; SET LR6 CR0 ;;
 ADDB LRD0 LR14 ; SET LR5 LR4 ; SET LR8 CR0 ;;
 DEC LR8 1 ; INC LR6 14 ;;
 transpose_microtile:
 SET LR2 LR12 ; SET LR3 LR13 ;;
 {{transpose_block(8, 'LR5', cr.in0, 1)}}
 INC LR8 1 ; INC LR5 1 ; ACTIVATE.QUANTIZE identity {{cr.transpose_ds}}.L {{qi}} {{s}} LR8 ; BLT.S LR8 LR6 transpose_microtile ;;
 SET LR10 {{cr.lanes_lo}} ; SET LR11 {{cr.lanes_hi}} ; SET LR6 CR0 ;;
 DEC LR6 7 ;;
 join_channel:
 SET LR0 LR10 ; SET LR1 LR11 ; SET LR5 CR0 ;;
 SET LR2 {{cr.lanes_lo}} ; SET LR3 {{cr.lanes_hi}} ;;
 {{transpose_block(16, 'LR5', s, 8)}}
 INC LR9 1 ; INC LR6 1 ; ADDBI LRD10 8 ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{s}} LR9 ; BLT.S LR6 CR0 join_channel ;;
 INC LR14 8 ; BLT.S LR14 LR7 transpose_group ;;
 INC LR4 128 ;;
 BLT.S LR4 {{cr.spatial}} transpose_tile ;;
 SET LR15 CR0 ; SET LR13 LR9 ;;
 INC LR13 1 ;;
 {{halo('bottom_halo', in0_d1+1)}}

{# Stream spatial windows over three cyclic slots. Horizontal masking
   keeps each packed row independent; the end tiles provide vertical zeros. #}
{% set panel = 12 if in0_d1 % 12 == 0 else 8 %}
{% set panels = in0_d1 // panel %}
{% set weight_stride = 1 + kh * kw * ib %}
{% macro mac(y,x,first) %}
 {% if x == -1 and y == -1 %}{% if first %}{{'DEC LR5 1' if width == 128 else 'INC LR5 ' ~ (127-width)}}{% else %}{{'INC LR5 254' if width == 128 else 'DEC LR5 ' ~ (2*width+2)}}{% endif %}{% elif x == -1 %}INC LR5 {{width-2}}{% else %}INC LR5 1{% endif %} ; INC LR6 1 ;
 MULT.RC.VE LR5 LR6 0 {{'LR3' if x == -1 else ('LR4' if x == 1 else 'LR0')}} {{packed}} {{qi}} ; ACC.ADD
 {% if y == -1 and x == -1 and not first %}; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{s}} LR2{% elif y == 0 and x == -1 %}; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{s}} LR1{% elif y == 1 and x == 1 %}; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{s}} LR0{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 INC LR1 192 ; INC LR2 128 ; SET LR3 CR1 ;;
 ADD LR1 LR1 LR1 ; SET LR4 CR0 ; SET LR12 CR0 ;;
 DEC LR4 1 ; SET LR15 LR13 ; SET LR13 CR0 ;;
 output_channel:
 {{value('LR8', 16 + in0_d1)}}
 SET LR14 LR13 ;;
 INC LR14 {{panels+1}} ;;
 output_tile:
 SET LR7 LR13 ; SET LR10 LR8 ; SET LR9 LR8 ;;
 DEC LR9 {{in0_d1}} ; SET LR11 LR8 ; LD.MULT R0 LR7 {{cr.weights}} ;;
 INC LR11 {{in0_d1}} ; INC LR7 1 ; LD.MULT.CYCLIC LR9 {{s}} LR1 ;;
 LD.MULT.CYCLIC LR10 {{s}} LR0 ; MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
 LD.MULT.CYCLIC LR11 {{s}} LR2 ;;
 weight_panel:
 LD.MULT R0 LR7 {{cr.weights}} ; SET LR6 LR4 ; SET LR5 LR1 ;;
 {% for c in range(panel) %}{% for y in range(-1,2) %}{% for x in range(-1,2) %}{{mac(y,x,c == 0)}}{% endfor %}{% endfor %}{% endfor %}
 INC LR7 1 ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{s}} LR2 ;;
 BLT.S LR7 LR14 weight_panel ;;
 SET LR13 LR14 ;;
 DEC LR13 {{panels+1}} ;;
 ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR12 ; INC LR8 {{in0_d1}} ;;
 INC LR12 1 ; BLT.S LR8 LR15 output_tile ;;
 INC LR13 {{weight_stride}} ;;
 {{value('LR7', weight_stride*out0_d1)}}
 BLT.S LR13 LR7 output_channel ;;
 HALT ;;
{% else %}
{% macro tap(y,x) %}
 SET LR6 LR10 ; SET LR7 LR11 ; SET LR4 LR9 ;;
 {% if y-padding < 0 %}DEC LR6 {{padding-y}} ; SUB LR4 LR4 {{cr.pitch}}.L ;;{% elif y-padding > 0 %}INC LR6 {{y-padding}} ; ADD LR4 LR4 {{cr.pitch}}.L ;;{% endif %}
 {% if x-padding < 0 %}DEC LR7 {{padding-x}} ; DEC LR4 {{ib*(padding-x)}} ;;{% elif x-padding > 0 %}INC LR7 {{x-padding}} ; INC LR4 {{ib*(x-padding)}} ;;{% endif %}
 {% set standard = kh == 3 and kw == 3 and padding == 1 %}
 {% if not standard or y < padding %}BLT.S LR6 CR0 skip_{{y}}_{{x}} ;;{% endif %}
 {% if not standard or y > padding %}BGE.S LR6 {{cr.input_hw}}.H skip_{{y}}_{{x}} ;;{% endif %}
 {% if not standard or x < padding %}BLT.S LR7 CR0 skip_{{y}}_{{x}} ;;{% endif %}
 {% if not standard or x > padding %}BGE.S LR7 {{cr.input_hw}}.L skip_{{y}}_{{x}} ;;{% endif %}
 LD.MULT R0 LR4 {{cr.in0}} ;;
 {% for b in range(ib) %}
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR12 ; INC LR4 1 ;;
 MULT.RC.VV LR12 R0 0 LR12 {{ds}} {{qi}} ; AGG.SUM LR3 {{ds}} ; INC LR5 1{% if not loop.last %} ; LD.MULT R0 LR4 {{cr.in0}}{% endif %} ;;
 {% endfor %}
 B end_{{y}}_{{x}} ;;
 skip_{{y}}_{{x}}:
 INC LR5 {{ib}} ;;
 end_{{y}}_{{x}}:
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR12 CR0 ;;
 {{value('LR13', 128 if out0_d2*out0_d3 >= 128 else out0_d2*out0_d3)}}
 {{value('LR14', out0_d2*stride)}}
 {{value('LR15', out0_d3*stride)}}
 channel:
 SET LR9 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 tile:
 SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{cr.weights}} LR12 ;;
 MULT.RC.VE LR12 CR1 0 LR12 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
 pixel:
 SET LR5 LR1 ;;
 INC LR5 1 ;;
 {% for y in range(kh) %}{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}{% endfor %}
 INC LR3 1 ; INC LR11 {{stride}} ; INC LR9 {{stride*ib}} ;;
 BLT.S LR11 LR15 no_wrap ;;
 SET LR11 CR0 ; INC LR10 {{stride}} ;;
 {{value('LR8', (in0_d3-out0_d3)*stride*ib)}}
 ADD LR9 LR9 LR8 ;;
 no_wrap:
 BLT.S LR3 LR13 pixel ;;
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{qo}} {{cr.out0}} LR2 ;;
 INC LR2 1 ;;
 BLT.S LR10 LR14 tile ;;
 INC LR0 1 ; INC LR1 {{1+kh*kw*ib}} ;;
 {{value('LR8', out0_d1)}}
 BLT.S LR0 LR8 channel ;;
 HALT ;;
{% endif %}
