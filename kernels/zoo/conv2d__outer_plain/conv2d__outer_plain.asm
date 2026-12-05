{% set ib = (in0_d1 + 127) // 128 %}
{% set groups8 = (in0_d1 + 7) // 8 %}
{% set tiles = (out0_d2 * out0_d3 + 127) // 128 %}
{% set pix = out0_d2 * out0_d3 %}
{% set xp = (out0_d3 + ((out0_d3 + [2,128//out0_d2]|max - 1)//([2,128//out0_d2]|max)) - 1) // ((out0_d3 + [2,128//out0_d2]|max - 1)//([2,128//out0_d2]|max)) %}
{% set parts = 1 if kh > 1 and kw > 1 else 2 %}
{% set introws = tiles * 8 %}
{% set spatial = kh == 3 and kw == 3 and stride == 1 %}
{% set planar = cr.planes %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set ds = cr.dstruct ~ '.L' %}
{% set tend = cr.dstruct ~ '.H' %}
{% macro value(reg, n) %}
 SET {{reg}} CR0 ;;
 {% set sign = 'INC' if n >= 0 else 'DEC' %}
 {% set mag = n|abs %}
 {% set hi = mag %}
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
 {% elif mag %}{{sign}} {{reg}} {{hi}} ;;
 {% endif %}
{% endmacro %}
{% if in0_d1 == 64 and kh == 3 and kw == 3 and stride == 1 and padding == 1 and xp == 2 %}
{% set h = in0_d2 %}{% set w = in0_d3 %}
{% macro pair(axis) %}
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
 {% if axis == 'v' %}SET LR2 LR10 ;;{% endif %}
 {{value('LR11',w-1)}}{{value('LR12',h-1)}}
 {% if axis == 'h' %}{{value('LR13',-1)}}{{value('LR14',1)}}{% else %}{{value('LR13',-w)}}{{value('LR14',w)}}{% endif %}
 pack_x_{{axis}}:
 SET LR5 LR3 ; SET LR6 CR0 ;
 {% if axis == 'h' %}INC LR2 1{% endif %} ;;
 pack_y_{{axis}}:
 {% for s in range(2) %}
 {% set k = 'LR3' if axis == 'h' else 'LR6' %}
 BEQ {{k}} {{'CR0' if s == 0 else ('LR11' if axis == 'h' else 'LR12')}} zero_{{axis}}_{{s}} ;;
 ADD LR7 LR5 {{'LR13' if s == 0 else 'LR14'}} ; LD.MULT R0 LR7 {{cr.in0}} ;;
 MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.STRIDE 64 off on {{'LR0' if s == 0 else 'LR1'}} ; B joined_{{axis}}_{{s}} ;;
 zero_{{axis}}_{{s}}:
 MULT.VE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.STRIDE 64 off on {{'LR0' if s == 0 else 'LR1'}} ;;
 joined_{{axis}}_{{s}}:
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.planes}} LR2 ;;
 INC LR2 1 ; INC LR6 1 ; INC LR5 {{w}} ; BLT.S LR6 LR12 pack_y_{{axis}} ;;
 {% if axis == 'h' %}INC LR2 1 ;;{% endif %}
 INC LR3 1 ; BLT.S LR3 LR11 pack_x_{{axis}} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ;;
 INC LR1 2 ;;
 {{pair('h')}}
 {# The two guard rows for the horizontal pairs are written explicitly. #}
 SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
 INC LR4 {{h+1}} ;;
 MULT.VE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ;;
 guards:
 ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.planes}} LR2 ;;
 ADD LR2 LR2 LR4 ;;
 ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.planes}} LR2 ;;
 INC LR2 1 ; INC LR3 1 ; BLT.S LR3 LR11 guards ;;
 {# Vertical pairs follow the horizontal bank. #}
 {{value('LR10',w*(h+2))}}
 {{pair('v')}}

 {{value('LR1',128)}}{{value('LR2',256)}}{{value('LR3',384)}}
 {{value('LR4',6*(out0_d1-1))}}
 SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
 paired_co:
 SET LR9 CR0 ; SET LR10 CR0 ; SET LR8 CR0 ;;
 paired_tile:
 LD.MULT.CYCLIC LR6 {{cr.weights}} LR0 ; SET LR11 LR6 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ;;
 {% for r in range(1,4) %}INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR{{r}} ;;{% endfor %}
 SET LR12 CR0 ;;
 DEC LR12 1 ;;
 {% for x in range(2) %}
 {% if x and w % 2 %}{{value('LR5',w)}}BEQ LR9 LR5 center_one ;;{% endif %}
 SET LR13 LR10 ; SET LR14 LR9 ;;
 {{value('LR15',w*(h+2)-1)}}ADD LR15 LR15 LR8 ;;
 SET LR5 CR0 ;;
 INC LR5 {{h*(x+1)-1}} ;;
 LD.MULT R0 LR13 {{cr.planes}} ;;
 paired_y_{{x}}:
 {% for p in range(4) %}
 MULT.RC.VV LR{{p}} R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR12 {{ds}}
 {%- if p < 2 %} ; LD.MULT R0 LR13 {{cr.planes}} ; INC LR13 1{% if p == 0 %} ; INC LR12 1{% endif %}
 {%- elif p == 2 %} ; LD.MULT R0 LR15 {{cr.planes}} ; INC LR15 1
 {%- else %} ; DEC LR13 1 ; LD.MULT R0 LR13 {{cr.planes}} ; BLT.S LR12 LR5 paired_y_{{x}}
 {%- endif %} ;;
 {% endfor %}
 INC LR9 1 ; INC LR10 {{h+2}} ; INC LR8 {{h}} ;;
 {% endfor %}
 SET LR14 LR9 ;;
 DEC LR14 2 ; B center ;;
 {% if w % 2 %}center_one: SET LR14 LR9 ;; DEC LR14 1 ;;{% endif %}
 center:
 INC LR11 1 ; LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ; SET LR12 CR0 ;;
 DEC LR12 1 ;;
 center_x:
 SET LR13 LR14 ; SET LR5 CR0 ;;
 LD.MULT R0 LR13 {{cr.in0}} ; INC LR5 {{h-2}} ;;
 center_y:
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR12 {{ds}} ; INC LR12 1 ; INC LR13 {{w}} ; DEC LR5 1 ; LD.MULT R0 LR13 {{cr.in0}} ; BLT.S CR0 LR5 center_y ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR12 {{ds}} ; INC LR12 1 ; INC LR14 1 ;;
 BLT.S LR14 LR9 center_x ;;
 {{value('LR5',w)}}
 {% if w % 2 %}BEQ LR9 LR5 paired_tail ;;{% endif %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.dimensions}}.L {{qo}} {{cr.out0}} LR7 ;;
 INC LR7 1 ; BLT.S LR9 LR5 paired_tile ;;
 {% if w % 2 %}B paired_next ;;
 paired_tail:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.dimensions}}.H {{qo}} {{cr.out0}} LR7 ;;
 INC LR7 1 ;;
 paired_next:
 {% endif %}
 INC LR6 6 ; BLT.S LR6 LR4 paired_co ;;
 HALT ;;
{% elif cin == 64 and kh == 1 and kw == 1 and padding == 0 and out0_d2 % 4 == 0 and out0_d2 <= 32 %}
{% set h = out0_d2 %}{% set full = pix//128 %}{% set spans = full*8 %}
{% set pitch = stride*in0_d3 %}{% set wrap = stride-(h-1)*pitch %}
{% if full %}
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR15 CR0 ;;
 {{value('LR8',pitch)}}{{value('LR9',wrap)}}{{value('LR10',spans-1)}}{{value('LR11',56)}}
 pt_group:
 SET LR0 {{cr.seq0}} ; SET LR1 {{cr.seq1}} ; SET LR4 CR0 ;;
 ADDB LRD0 LR6 ; SET LR7 CR0 ; LD.MULT R0 LR4 {{cr.in0}} ;;
 pt_spans:
 {% for s in range(h//(16 if h%16==0 else 8 if h%8==0 else 4)) %}
 SET LR2 {{cr.seq0}} ; SET LR3 {{cr.seq1}} ;;
 {% for p in range(16) %}
 MULT.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.RESHAPE LRD0 LRD2 0{% if p %} ; ADDBI LRD2 8{% endif %}
 {%- if p < 15 %} ; ADD LR4 LR4 {{'LR9' if (16*s+p+1)%h==0 else 'LR8'}} ; LD.MULT R0 LR4 {{cr.in0}}{% else %} ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.planes}} LR5 ; BEQ LR7 LR10 pt_span_end{% endif %} ;;
 {% endfor %}
 INC LR5 1 ; INC LR7 1 ; ADD LR4 LR4 {{'LR9' if (16*s+16)%h==0 else 'LR8'}} ; LD.MULT R0 LR4 {{cr.in0}} ;;
 {% endfor %}
 B pt_spans ;;
 pt_span_end:
 INC LR5 1 ; INC LR6 8 ; BLT.S LR6 LR11 pt_group ;;

 SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
 {{value('LR9',64*tiles)}}{{value('LR10',full-1)}}{{value('LR11',63)}}
 pt_channel:
 SET LR0 {{cr.seq0}} ; SET LR1 {{cr.seq1}} ; SET LR4 LR6 ;;
 {% for i in range(3) %}ADD LR0 LR0 LR0 ; ADD LR1 LR1 LR1 ;;{% endfor %}
 ADDB LRD0 LR7 ; SET LR5 CR0 ; ADD LR12 LR9 LR8 ;;
 pt_tile_transpose:
 SET LR2 {{cr.seq0}} ; SET LR3 {{cr.seq1}} ; LD.MULT R0 LR4 {{cr.planes}} ;;
 {% for i in range(8) %}
 MULT.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.RESHAPE LRD0 LRD2 0{% if i %} ; ADDBI LRD0 -64 ; ADDBI LRD2 8{% endif %} ;;
 MULT.VE LR15 CR1 0 LR15 {{ds}} {{qi}} ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD0 64 ; ADDBI LRD2 8 ; INC LR4 1{% if i < 7 %} ; LD.MULT R0 LR4 {{cr.planes}}{% endif %} ;;
 {% endfor %}
 ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.planes}} LR12 ; ADDBI LRD0 -64 ;;
 INC LR12 64 ; INC LR5 1 ; BLT.S LR5 LR10 pt_tile_transpose ;;
 INC LR8 1 ; INC LR7 1 ;;
 BGE.S LR8 {{cr.tile_step}} pt_transposed ;;
 BLT.S LR7 {{cr.tail_start}} pt_channel ;;
 SET LR7 CR0 ; INC LR6 {{spans}} ; B pt_channel ;;
 pt_transposed:
{% endif %}
 {% set wr = 3 if pix%128 else 2 %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 DEC LR6 1 ;;
 {{value('LR15',-1)}}
 {{value('LR2',128)}}{{value('LR3',61)}}{{value('LR7',wr*(out0_d1-1))}}
 {{value('LR8',64*tiles)}}{{value('LR9',64*tiles+64*full-1)}}
 {{value('LR13',pitch)}}{{value('LR14',wrap)}}
 {% if pix%128 %}{{value('LR11',stride*(full*128//h)+(full*128%h)*pitch)}}{% endif %}
 pt_co:
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR2 ; SET LR4 LR5 ; SET LR10 LR8 ;;
 INC LR4 1 ; LD.MULT R0 LR4 {{cr.weights}} ;;
 {% if full %}
 pt_tile:
 MULT.RC.VE LR2 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR1 LR15 ; LD.MULT.CYCLIC LR10 {{cr.planes}} LR0 ;;
 pt_mac:
 MULT.RC.VE LR0 LR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR1 1 ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.planes}} LR0 ; BLT.S LR1 LR3 pt_mac ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR1 1 ; INC LR10 1 ; INC LR6 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR6 ; BLT.S LR10 LR9 pt_tile ;;
 {% endif %}
 {% if pix%128 %}
 INC LR4 1 ; LD.MULT R1 LR4 {{cr.weights}} ; SET LR12 LR11 ;;
 MULT.RC.VE LR2 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR1 LR15 ; INC LR6 1 ; LD.MULT.CYCLIC LR12 {{cr.in0}} LR0 ;;
 {% for x in range((pix%128 + full*128%h+h-1)//h) %}
 {% for y in range(h if x else h-full*128%h) %}
 {% set i = y + (0 if x == 0 else x*h-full*128%h) %}
 {% if i < pix%128 %}
 MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR1 {{ds}} ; INC LR1 1 ;;
 MULT.RC.VV LR0 R1 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR1 {{ds}}
 {%- if i+1 < pix%128 %} ; ADD LR12 LR12 {{'LR14' if (full*128+i+1)%h == 0 else 'LR13'}} ; LD.MULT.CYCLIC LR12 {{cr.in0}} LR0{% else %} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{tend}} {{qo}} {{cr.out0}} LR6{% endif %} ;;
 {% endif %}
 {% endfor %}{% endfor %}
 {% endif %}
 INC LR5 {{wr}} ; BLT.S LR5 LR7 pt_co ;;
 HALT ;;
{% elif kh == 1 and kw == 1 and padding == 0 and ib <= 2 and out0_d2 <= 32 %}
{% set h = out0_d2 %}{% set w = out0_d3 %}
{% set dx = stride*ib %}
{% macro point(cols) %}
 MULT.RC.VE LR2 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR11 LR8 ; SET LR12 CR0 ; LD.MULT R0 LR8 {{cr.in0}} ;;
 DEC LR12 1 ;;
 {% for x in range(cols) %}{% for y in range(h) %}{% for b in range(ib) %}
 {% set last = x == cols-1 and y == h-1 and b == ib-1 %}
 MULT.RC.VV LR{{b}} R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR12 {{ds}}{% if b == 0 %} ; INC LR12 1{% endif %}
 {%- if last %} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.dimensions}}{{'.L' if cols == xp else '.H'}} {{qo}} {{cr.out0}} LR6
 {%- else %} ; {% if b < ib-1 %}INC LR11 1{% elif y < h-1 %}ADD LR11 LR11 LR3{% else %}ADD LR11 LR11 LR4{% endif %} ; LD.MULT R0 LR11 {{cr.in0}}
 {%- endif %} ;;
 {% endfor %}{% endfor %}{% endfor %}
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 {{value('LR1',128)}}{{value('LR2',256)}}
 {{value('LR3',stride*in0_d3*ib-(ib-1))}}
 {{value('LR4',dx-(h-1)*stride*in0_d3*ib-(ib-1))}}
 {{value('LR7',(out0_d1-1)*(1+ib))}}{{value('LR9',(w//xp-1)*xp*dx)}}
 point_co:
 LD.MULT.CYCLIC LR5 {{cr.weights}} LR2 ; SET LR8 CR0 ; SET LR15 LR5 ;;
 {% for b in range(ib) %}INC LR15 1 ; LD.MULT.CYCLIC LR15 {{cr.weights}} LR{{b}} ;;{% endfor %}
 {% if w >= xp %}
 point_tile:
 {{point(xp)}}
 INC LR8 {{xp*dx}} ; INC LR6 1 ; BLT.S LR8 LR9 point_tile ;;
 {% endif %}
 {% if w % xp %}{{point(w % xp)}}INC LR6 1 ;;{% endif %}
 INC LR5 {{1+ib}} ; BLT.S LR5 LR7 point_co ;;
 HALT ;;
{% else %}
{# Channel dot products: keep one vertical group of weights resident while
   walking the height lanes of the two output columns. #}
{% set h = out0_d2 %}{% set w = out0_d3 %}
{% set dx = stride*ib %}{% set pitch = in0_d3*ib %}
{% set vf = kh == 3 and kw == 3 and padding == 1 and stride == 1 and 3 <= h <= 32 and w % xp == 0 and xp >= 2 %}
{% macro dot(slot, update='', load=true, branch='') %}
 MULT.RC.VV LR{{slot}} R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR12 {{ds}}{{update}}{% if load %} ; LD.MULT R0 LR11 {{cr.in0}}{% endif %}{{branch}} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 {{value('LR1',128)}}{{value('LR2',256)}}{{value('LR3',pitch * (stride if kh == 1 and padding == 0 else 1))}}
 {{value('LR7',(out0_d1-1)*(1+kh*kw*ib))}}
 {% if vf %}{{value('LR13',ib-(h-1)*pitch)}}{% endif %}
 direct_co:
 SET LR8 CR0 ;;
 direct_tile:
 SET LR15 LR5 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR14 LR8 ; SET LR10 CR0 ;;
 {% if padding %}DEC LR14 {{padding*ib}} ;;{% endif %}
 direct_group:
 {% for y in range(kh) %}INC LR15 1 ; LD.MULT.CYCLIC LR15 {{cr.weights}} LR{{y}} ;;{% endfor %}
 {% if vf %}
 SET LR9 LR14 ; SET LR12 CR0 ; ADD LR4 LR14 {{cr.tile_step}} ;;
 DEC LR12 1 ; DEC LR4 {{ib}} ; BGE.S LR9 CR0 direct_right ;;
 INC LR9 {{ib}} ; INC LR12 {{h}} ;;
 direct_right:
 BLT.S LR4 {{cr.seq0}}.H direct_clip_done ;;
 SET LR4 {{cr.seq0}}.H ;;
 DEC LR4 {{ib}} ;;
 direct_clip_done:
 SET LR11 LR9 ;;
 LD.MULT R0 LR11 {{cr.in0}} ;;
 direct_fast_col:
 {{dot(1,' ; INC LR12 1 ; ADD LR11 LR11 LR3')}}
 {{dot(2,' ; SUB LR11 LR11 LR3')}}
 {% for y in range(h-2) %}
 {{dot(0,' ; INC LR12 1 ; ADD LR11 LR11 LR3')}}
 {{dot(1,' ; ADD LR11 LR11 LR3')}}
 {{dot(2,' ; SUB LR11 LR11 LR3')}}
 {% endfor %}
 {{dot(0,' ; INC LR12 1 ; ADD LR11 LR11 LR3')}}
 {{dot(1,' ; ADD LR11 LR11 LR13 ; INC LR9 ' ~ ib,true,' ; BLT.S LR9 LR4 direct_fast_col')}}
 {% else %}
 SET LR9 LR14 ; SET LR12 CR0 ; SET LR4 LR8 ;;
 DEC LR12 1 ;;
 direct_column:
 {% if padding or kw > 1 %}
 BLT.S LR9 CR0 direct_skip ;;
 BGE.S LR9 {{cr.seq0}}.H direct_skip ;;
 {% endif %}
 {% if kh == 3 and padding == 1 and stride == 1 %}
 {# First y has no top tap. After the first y, the input pointer
    denotes the top tap. Two forward loads and one backward load
    move the window down by one row without a separate address word. #}
 SET LR11 LR9 ; SET LR13 LR12 ;;
 LD.MULT R0 LR11 {{cr.in0}} ; INC LR13 {{h-1}} ;;
 {{dot(1,' ; INC LR12 1 ; ADD LR11 LR11 LR3')}}
 {{dot(2,' ; SUB LR11 LR11 LR3')}}
 direct_y:
 {{dot(0,' ; INC LR12 1 ; ADD LR11 LR11 LR3')}}
 {{dot(1,' ; ADD LR11 LR11 LR3')}}
 {{dot(2,' ; SUB LR11 LR11 LR3',true,' ; BLT.S LR12 LR13 direct_y')}}
 {{dot(0,' ; INC LR12 1 ; ADD LR11 LR11 LR3')}}
 {{dot(1,'',false)}}
 {% elif kh == 1 and padding == 0 %}
 SET LR11 LR9 ; SET LR13 LR12 ;;
 LD.MULT R0 LR11 {{cr.in0}} ; INC LR13 {{h-1}} ;;
 {% if h > 1 %}
 direct_y:
 {{dot(0,' ; INC LR12 1 ; ADD LR11 LR11 LR3',true,' ; BLT.S LR12 LR13 direct_y')}}
 {% endif %}
 {{dot(0,' ; INC LR12 1',false)}}
 {% else %}
 {# Other window geometries use bounds checks before each tap. #}
 SET LR13 CR0 ; SET LR11 LR9 ;;
 {% if padding %}DEC LR13 {{padding}} ; SUB LR11 LR11 LR3 ;;{% endif %}
 direct_y:
 INC LR12 1 ;;
 {% for y in range(kh) %}
 BLT.S LR13 CR0 direct_missing_{{y}} ;;
 BGE.S LR13 {{cr.taps}}.L direct_missing_{{y}} ;;
 LD.MULT R0 LR11 {{cr.in0}} ;;
 {{dot(y,'',false)}}
 direct_missing_{{y}}:
 ADD LR11 LR11 LR3 ; INC LR13 1 ;;
 {% endfor %}
 {% for y in range(kh-stride) %}SUB LR11 LR11 LR3 ;;{% endfor %}
 {% for y in range(stride-kh) %}ADD LR11 LR11 LR3 ;;{% endfor %}
 {% if kh > stride %}DEC LR13 {{kh-stride}} ;;{% elif stride > kh %}INC LR13 {{stride-kh}} ;;{% endif %}
 BLT.S LR13 {{cr.taps}}.H direct_y ;;
 {% endif %}
 {% if padding or kw > 1 %}
 B direct_column_end ;;
 direct_skip:
 INC LR12 {{h}} ;;
 direct_column_end:
 {% endif %}
 INC LR4 {{dx}} ; INC LR9 {{dx}} ;;
 BGE.S LR4 {{cr.seq0}}.L direct_group_end ;;
 SUB LR13 LR4 LR8 ;;
 BLT.S LR13 {{cr.tile_step}} direct_column ;;
 direct_group_end:
 {% endif %}
 INC LR14 1 ; INC LR10 1 ; BLT.S LR10 {{cr.seq1}}.H direct_group ;;
 {% if w % xp %}BGE.S LR8 {{cr.tail_start}} direct_tail ;;{% endif %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.dimensions}}.L {{qo}} {{cr.out0}} LR6 ; B direct_stored ;;
 {% if w % xp %}
 direct_tail:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.dimensions}}.H {{qo}} {{cr.out0}} LR6 ;;
 {% endif %}
 direct_stored:
 {% if vf %}
 INC LR6 1 ; INC LR8 {{xp*dx}} ;;
 BLT.S LR8 {{cr.seq0}}.L direct_tile ;;
 {% else %}
 INC LR6 1 ; INC LR8 {{xp*dx}} ; BLT.S LR4 {{cr.seq0}}.L direct_tile ;;
 {% endif %}
 INC LR5 {{1+kh*kw*ib}} ; BLT.S LR5 LR7 direct_co ;;
 HALT ;;
{% endif %}
{% if false %}
{% if 128 <= in0_d1 <= 256 and kh == 1 and kw == 1 and padding == 0 and pix <= 256 %}
{# Small pointwise planes: keep the weights resident while reducing input
   channels directly into the packed output pixel slots. #}
{% macro point_pixel(last, rowend=false, cond='', stepreg='LR11') %}
 {% for b in range(ib) %}
 MULT.RC.VV {{ 'LR0' if b == 0 else 'LR1' }} R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR5 {{ds}}{% if b == 0 %} ; INC LR5 1{% endif %}
 {%- if b == 0 and ib > 1 %} ; INC LR4 1 ; LD.MULT R0 LR4 {{cr.in0}}
 {%- elif rowend %} ; ADD LR4 LR4 {{stepreg}}{% if not last %} ; LD.MULT R0 LR4 {{cr.in0}}{% endif %}
 {%- elif not last %} ; INC LR4 {{stride*ib-(ib-1)}} ; LD.MULT R0 LR4 {{cr.in0}}
 {%- endif %} {{cond if loop.last else ''}} ;;
 {% endfor %}
{% endmacro %}
{% macro segment(n, stepreg, tag, repeats, repeat_bound) %}
 {% if n > 0 %}
 {% if n <= 32 %}
 LD.MULT R0 LR4 {{cr.in0}} {% if repeats > 1 %}; SET LR7 CR0{% endif %} ;;
 {% if repeats > 1 %}
 seg_{{tag}}:
 {% for j in range(n) %}
 {{point_pixel(false, loop.last, '; INC LR7 1 ; BLT.S LR7 ' ~ repeat_bound ~ ' seg_' ~ tag if loop.last else '', stepreg)}}
 {% endfor %}
 {% endif %}
 {% for j in range(n) %}
 {{point_pixel(loop.last, loop.last, '',stepreg)}}
 {% endfor %}
 {% else %}
 {{value('LR8',n-2)}}
 {% if repeats > 1 %}SET LR7 CR0 ;;{% endif %}
 seg_{{tag}}:
 LD.MULT R0 LR4 {{cr.in0}} ; SET LR6 CR0 ;;
 {% if n > 1 %}
 march_{{tag}}:
 {{point_pixel(false, false, '; INC LR6 1 ; BLT.S LR6 LR8 march_' ~ tag)}}
 {% endif %}
 {{point_pixel(true, true, '',stepreg)}}
 {% if repeats > 1 %}BLT.S LR7 {{repeat_bound}} more_{{tag}} ;; B end_{{tag}} ;; more_{{tag}}: INC LR7 1 ; B seg_{{tag}} ;; end_{{tag}}:{% endif %}
 {% endif %}
 {% endif %}
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 INC LR1 128 ; SET LR3 CR0 ; SET LR10 CR0 ;;
 DEC LR2 1 ; DEC LR3 1 ;;
 {{value('LR15',256)}}
 {{value('LR14',out0_d1-1)}}
 {{value('LR11',stride*(in0_d3-out0_d3+1)*ib-(ib-1))}}
 {{value('LR9',stride*ib-(ib-1))}}
 {% for t in range(tiles) %}
 {% set beg = t*128 %}{% set end = [beg+128,pix]|min %}
 {% set pre = [end-beg,(-beg)%out0_d3]|min %}
 {% set rows = (end-beg-pre)//out0_d3 %}
 {% if rows > 1 %}{{value('LR'~(12+t), rows-(2 if out0_d3 <= 32 else 1))}}{% endif %}
 {% endfor %}
 point_channel:
 INC LR3 1 ; LD.MULT.CYCLIC LR3 {{cr.weights}} LR15 ; SET LR4 CR0 ;;
 INC LR3 1 ; LD.MULT.CYCLIC LR3 {{cr.weights}} LR0 ;;
 {% if ib == 2 %}INC LR3 1 ; LD.MULT.CYCLIC LR3 {{cr.weights}} LR1 ;;{% endif %}
 {% for t in range(tiles) %}
 {% set beg = t*128 %}{% set end = [beg+128,pix]|min %}
 {% set prefix = [end-beg, (-beg) % out0_d3]|min %}
 {% set runs = (end-beg-prefix)//out0_d3 %}
 {% set suffix = end-beg-prefix-runs*out0_d3 %}
 SET LR5 CR0 ;;
 MULT.RC.VE LR15 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; DEC LR5 1 ;;
 {{segment(prefix, 'LR11', 'pre'~t, 1, 'LR'~(12+t))}}
 {{segment(out0_d3 if runs else 0, 'LR11', 'rows'~t, runs, 'LR'~(12+t))}}
 {{segment(suffix, 'LR9', 'end'~t, 1, 'LR'~(12+t))}}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds if end-beg == 128 else tend}} {{qo}} {{cr.out0}} LR2 ; INC LR2 1 {% if loop.last %}; INC LR10 1 ; BLT.S LR10 LR14 point_channel{% endif %} ;;
 {% endfor %}
 HALT ;;
{% else %}

{# Transpose 16 pixels by 8 channels per intermediate row. #}
 SET LR15 CR0 ;;  # destination plane cursor
 {{ value('LR10', -padding * in0_d3 * ib) }}
 vertical:
 SET LR8 CR0 ; SET LR9 CR0 ; SET LR6 CR0 ;;
 {% if stride == 1 %}
 {{ value('LR11', (in0_d2*in0_d3-15)*ib) }}
 {% else %}
 {{ value('LR11', (in0_d3-out0_d3)*2*ib) }}
 {{ value('LR13', out0_d3-1) }}
 {% endif %}
 SET LR14 CR0 ;;
 group8:
 ADD LR4 LR10 LR9 ; SET LR5 CR0 ;;
 SET LR12 CR0 ;;
 {% if stride == 1 %}
 {{ value('LR13', in0_d2*in0_d3*ib) }}
 ADD LR13 LR13 LR9 ;;
 {% endif %}
 SET LR0 {{cr.seq0}} ; SET LR1 {{cr.seq1}} ; SET LR2 {{cr.seq0}} ;;
 ADDB LRD0 LR8 ; SET LR3 {{cr.seq1}} ;;
 {% for d in range(4) %}ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;{% endfor %}
 ADD LR7 LR9 LR11 ;;
 span:
 {% if stride == 1 %}
 BLT.S LR4 LR9 slow ;;
 BGE.S LR4 LR7 slow ;;
 LD.MULT R0 LR4 {{cr.in0}} ;;
 {% for p in range(16) %}
 MULT.VE LR14 CR1 0 LR14 {{ds}} {{qi}} ; ACC.RESHAPE LRD0 LRD2 0{% if not loop.first %} ; ADDBI LRD2 1{% endif %} ; INC LR4 {{ib}}{% if not loop.last %} ; LD.MULT R0 LR4 {{cr.in0}}{% endif %} ;;
 {% endfor %}
 B span_store ;;
 slow:
 {% endif %}
 {% for p in range(16) %}
 {% if stride == 1 %}
 BLT.S LR4 LR9 zero_pixel_{{p}} ;;
 BGE.S LR4 LR13 zero_pixel_{{p}} ;;
 {% else %}
 BGE.S LR5 {{cr.dimensions}}.L zero_pixel_{{p}} ;;
 {% endif %}
 LD.MULT R0 LR4 {{cr.in0}} ; B sample_{{p}} ;;
 zero_pixel_{{p}}:
 LD.MULT R0 LR14 {{cr.masks}} ;;
 sample_{{p}}:
 MULT.VE LR14 CR1 0 LR14 {{ds}} {{qi}} ; ACC.RESHAPE LRD0 LRD2 0{% if not loop.first %} ; ADDBI LRD2 1{% endif %} ; INC LR5 1 ;;
 {% if stride == 1 %}INC LR4 {{ib}} ;;
 {% else %}
 INC LR4 {{2*ib}} ; INC LR12 1 ; BLT.S LR12 LR13 slow_nowrap_{{p}} ;;
 SET LR12 CR0 ; ADD LR4 LR4 LR11 ;;
 slow_nowrap_{{p}}:
 {% endif %}
 {% endfor %}
 DEC LR5 16 ;;
 span_store:
 ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.tile_step}} LR6 ; ADDBI LRD2 -15 ;;
 INC LR6 1 ; INC LR5 16 ; BLT.S LR5 {{cr.dimensions}}.H span ;;
 {{ value('LR7',groups8*introws) }}
 BGE.S LR6 LR7 transpose_done ;;
 INC LR8 8 ;;
 {{ value('LR7',128) }}
 BLT.S LR8 LR7 group8 ;;
 SET LR8 CR0 ; INC LR9 1 ; B group8 ;;
 transpose_done:

{# Second transpose: gather the 16-pixel segments for each channel. #}
 SET LR6 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
 {{ value('LR11',128) }}{{ value('LR12',-8) }}{{ value('LR13',tiles-1) }}{{ value('LR14',in0_d1-1) }}
 channel_plane:
 SET LR4 LR6 ; SET LR5 CR0 ;;
 {% if spatial %}
 SET LR7 CR0 ;;
 MULT.VE LR7 CR0 0 LR7 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{planar}} LR15 ;;
 INC LR15 1 ;;
 {% endif %}
 plane_row:
 SET LR2 {{cr.seq0}} ; SET LR3 {{cr.seq1}} ; SET LR7 CR0 ;;
 SET LR0 {{cr.seq0}} ; SET LR1 {{cr.seq1}} ; LD.MULT R0 LR4 {{cr.tile_step}} ;;
 ADDB LRD0 LR8 ;;
 {% for n in range(8) %}
 MULT.VE LR7 CR1 0 LR7 {{ds}} {{qi}} ; ACC.RESHAPE LRD0 LRD2 0{% if not loop.first %} ; ADDB LRD0 LR12 ; ADDBI LRD2 8{% endif %} ;;
 MULT.VE LR7 CR1 0 LR7 {{ds}} {{qi}} ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD0 8 ; ADDBI LRD2 8 ; INC LR4 1{% if not loop.last %} ; LD.MULT R0 LR4 {{cr.tile_step}}{% endif %} ;;
 {% endfor %}
 {% if spatial %}
 ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{planar}} LR15 ;;
 INC LR15 1 ; INC LR5 1 ; BLT.S LR5 LR13 plane_row ;;
 MULT.VE LR7 CR0 0 LR7 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{planar}} LR15 ;;
 INC LR15 1 ;;
 {% else %}
 ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{planar}} LR15 ;;
 ADD LR15 LR15 {{cr.taps}} ; INC LR5 1 ; BLT.S LR5 LR13 plane_row ;;
 {% endif %}
 INC LR9 1 ; INC LR8 16 ; BGE.S LR9 LR14 planes_done ;;
 BLT.S LR8 LR11 same_group ;;
 SET LR8 CR0 ;;
 {% for k in range(0,introws,255) %}INC LR6 {{[255,introws-k]|min}} ;;{% endfor %}
 same_group:
 {% if not spatial %}SET LR15 LR9 ;;{% endif %}
 B channel_plane ;;
 planes_done:
 {% if spatial %}
 {{ value('LR14',2*in0_d3*ib) }}
 {% for k in range(0,in0_d3*ib,255) %}INC LR10 {{[255,in0_d3*ib-k]|min}} ;;{% endfor %}
 BGE.S LR10 LR14 vertical_done ;;
 B vertical ;;
 vertical_done:

{# Horizontal windows: the center and its adjacent tiles are in cyclic slots.
   Numeric masks zero shifts that cross the image's left or right edge. #}
 SET LR1 CR0 ;;
 patch_tile:
 SET LR0 CR0 ; SET LR2 LR1 ;;
 SET LR12 CR0 ;;
 DEC LR12 1 ;;
 {{ value('LR3',128) }}{{ value('LR4',256) }}{{ value('LR5',127) }}{{ value('LR6',129) }}
 {{ value('LR13',tiles-1) }}{{ value('LR14',kh*in0_d1-1) }}{{ value('LR15',tiles+2) }}
 INC LR2 1 ;;
 SET LR7 LR2 ; SET LR8 CR0 ;;
 ADD LR9 LR1 LR1 ;;
 INC LR9 1 ;;
 SET LR13 LR9 ;;
 INC LR13 1 ;;
 patch_channel:
 SET LR10 LR7 ; SET LR11 LR7 ; LD.MULT.CYCLIC LR7 {{cr.planes}} LR3 ;;
 DEC LR10 1 ; INC LR11 1 ; LD.MULT.CYCLIC LR10 {{cr.planes}} LR0 ;;
 LD.MULT R0 LR9 {{cr.masks}} ;;
 MULT.RC.VV LR5 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.tail_start}} LR12 ; INC LR12 1 ; LD.MULT.CYCLIC LR11 {{cr.planes}} LR4 ;;
 MULT.RC.VE LR3 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.tail_start}} LR12 ; INC LR12 1 ;;
 LD.MULT R0 LR13 {{cr.masks}} ;;
 MULT.RC.VV LR6 R0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ds}} {{qi}} {{cr.tail_start}} LR12 ; INC LR12 1 ; ADD LR7 LR7 LR15 ; INC LR8 1 ; BLT.S LR8 LR14 patch_channel ;;
 {% endif %}

{# One bundled multiply/load per input channel and tap. #}
{% macro panel(n, tag) %}
 {% if parts == 2 %}SET LR3 LR4 ;;{% endif %}
 {% for part in range(parts) %}
 {% if part %}SET LR4 LR3 ;;{% endif %}
 LD.MULT R0 LR5 {{cr.weights}} ; SET LR7 CR0 ;;
 LD.MULT.CYCLIC LR4 {{cr.tail_start}} LR0 ; DEC LR7 1 ; INC LR5 1 ;;
 {% if n > 1 %}
 mac_{{tag}}_{{part}}:
 MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.tail_start}} LR0 ; BLT.S LR7 {{ 'LR8' if n == 128 else 'LR9' }} mac_{{tag}}_{{part}} ;;
 {% endif %}
 MULT.RC.VE LR0 LR7 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR7 1 ; INC LR4 1 ;;
 {% endfor %}
{% endmacro %}
 {% set nt = kh * kw * in0_d1 %}
 SET LR0 CR0 ; SET LR2 CR0 ;;
 {% if not spatial %}SET LR1 CR0 ;;{% endif %}
 {{ value('LR8',125) }}{{ value('LR9',nt%128-3) }}
 {{ value('LR13',tiles-1) }}{{ value('LR14',out0_d1-1) }}{{ value('LR15',nt//128-1) }}
 dot_tile:
 SET LR5 CR0 ; SET LR6 LR1 ; SET LR10 CR0 ;;
 dot_channel:
 SET LR4 LR2 ; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR11 CR0 ; INC LR5 1 {% if parts == 2 %}; LD.MULT.CYCLIC LR5 {{cr.weights}} LR0{% endif %} ;;
 {% if parts == 2 %}
 MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; INC LR5 1 ;;
 {% endif %}
 {% if nt >= 128 %}
 full_panel:
 {{panel(128,'full')}}
 INC LR11 1 ; BLT.S LR11 LR15 full_panel ;;
 {% endif %}
 {% if nt % 128 %}{{panel(nt%128,'tail')}}{% endif %}
 {% if pix % 128 %}
 BEQ LR1 LR13 tail_store ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{qo}} {{cr.out0}} LR6 ; B stored ;;
 {% if pix % 128 %}
 tail_store:
 ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{tend}} {{qo}} {{cr.out0}} LR6 ;;
 {% endif %}
 stored:
 {% for a in range(0,tiles,255) %}INC LR6 {{[255,tiles-a]|min}} ;;{% endfor %}
 INC LR10 1 ; BLT.S LR10 LR14 dot_channel ;;
 {% if spatial %}INC LR1 1 ; BLT.S LR1 LR13 patch_tile ;;
 {% else %}INC LR1 1 ; ADD LR2 LR2 {{cr.taps}} ; BLT.S LR1 LR13 dot_tile ;;{% endif %}
 HALT ;;
{% endif %}
{% endif %}
