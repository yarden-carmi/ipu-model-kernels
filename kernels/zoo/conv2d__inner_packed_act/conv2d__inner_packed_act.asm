{% set w = in0_d3 %}{% set h = in0_d2 %}
{% set p = 128 // w %}{% set ox = out0_d3 %}{% set oy = out0_d2 %}
{% set co = out0_d1 %}{% set cb = (co + 7) // 8 %}{% set xb = (ox + 7) // 8 %}
{% set hybrid = p == 2 and h % 2 == 0 and stride == 2 %}
{% set qi = cr.qf_in0 ~ '.L' %}{% set qt = cr.ds_all ~ '.L' %}
{% set full = cr.ds_out ~ '.L' %}
{% set digits = 3 %}

{% macro seq(pair, spaced=false) %}
SET LR{{pair}} {{cr.step8lo if spaced else cr.seqlo}} ; SET LR{{pair+1}} {{cr.step8hi if spaced else cr.seqhi}}
{% endmacro %}
{% macro integer(reg, value) %}
SET {{reg}} CR0 ;;
{% for bit in range(16)|reverse %}
{% if value // (2**bit) >= 2 %}ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
{% if (value // (2**bit)) % 2 %}INC {{reg}} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}

{% if stride == 2 and p <= 2 and h % p == 0 %}
{% set t = h // p %}
{% set fd = cr.ds_all ~ '.H' %}
{# Split the low pixel bit into the row address, inserting the next
   channel bit at the high end of the lane address. #}
{% macro butterfly(s, zero, src, dst) %}
radix_{{s}}_{{'tail' if zero else 'pair'}}:
LD.MULT.CYCLIC LR4 {{cr.weights if zero else src}} LR1 ;;
radix_{{s}}_{{'tail' if zero else 'pair'}}_live:
MULT.RC.VE LR0 CR1 0 LR0 {{fd}} {{qi}} ; ACC.STRIDE 64 on off LR0{% if not zero %} ; LD.MULT.CYCLIC LR3 {{src}} LR1{% endif %} ;;
MULT.RC.VE LR1 CR1 0 LR0 {{fd}} {{qi}} ; ACC.STRIDE 64 on off LR2 ; ACTIVATE.QUANTIZE identity {{fd}} {{qi}} {{dst}} LR5 ; BEQ LR5 LR8 radix_{{s}}_{{'tail' if zero else 'pair'}}_last ;;
MULT.RC.VE LR0 CR1 0 LR0 {{fd}} {{qi}} ; ACC.STRIDE 64 on_inv off LR0 ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{src}} LR0 ;;
MULT.RC.VE LR1 CR1 0 LR0 {{fd}} {{qi}} ; ACC.STRIDE 64 on_inv off LR2 ; INC LR3 1 ; ACTIVATE.QUANTIZE identity {{fd}} {{qi}} {{dst}} LR6 ; INC LR6 1 ; B radix_{{s}}_{{'tail' if zero else 'pair'}}_live ;;
radix_{{s}}_{{'tail' if zero else 'pair'}}_last:
MULT.RC.VE LR0 CR1 0 LR0 {{fd}} {{qi}} ; ACC.STRIDE 64 on_inv off LR0 ; INC LR5 1 ;;
MULT.RC.VE LR1 CR1 0 LR0 {{fd}} {{qi}} ; ACC.STRIDE 64 on_inv off LR2 ; INC LR6 1 ; ACTIVATE.QUANTIZE identity {{fd}} {{qi}} {{dst}} LR6 ;;
{% endmacro %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
INC LR1 128 ; INC LR2 1 ; SET LR7 CR0 ;;
INC LR7 20 ;;
{% for s in range(7) %}
{% set src = cr.in0 if s == 0 else (cr.aligned if s % 2 else cr.spatial) %}
{% set dst = cr.spatial if s % 2 else cr.aligned %}
{% set chunk = (2**s)*t %}
{% set ng = (co + 2**s - 1) // 2**s %}
{% set pairs = ng // 2 %}
{{integer('LR9',chunk)}}
{{integer('LR10',2*chunk*pairs)}}
SET LR5 CR0 ;;
{% if pairs %}
radix_{{s}}_group:
ADD LR8 LR5 LR9 ; ADD LR3 LR5 LR9 ; ADD LR6 LR5 LR9 ;;
DEC LR8 1 ; DEC LR6 1 ; LD.MULT.CYCLIC LR5 {{src}} LR0 ; B radix_{{s}}_pair_live ;;
{{butterfly(s,false,src,dst)}}
ADD LR5 LR5 LR9 ;;
BLT.S LR5 LR10 radix_{{s}}_group ;;
{% endif %}
{% if ng % 2 %}
ADD LR8 LR5 LR9 ; ADD LR6 LR5 LR9 ; SET LR4 LR7 ;;
DEC LR8 1 ; DEC LR6 1 ; LD.MULT.CYCLIC LR5 {{src}} LR0 ; B radix_{{s}}_tail ;;
{{butterfly(s,true,src,dst)}}
{% endif %}
{% endfor %}

{# Channel-lane stencil in the transposed view: x steps by the packed
   height, and the odd-y half (when packed in pairs) is a separate plane. #}
{{integer('LR10',t)}}
{{integer('LR11',w*t if p == 2 else 1)}}
{{integer('LR12',ox-1)}}
{{integer('LR13',oy-1)}}
SET LR4 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
DEC LR4 1 ;;
conv_y:
SET LR6 LR5 ; ADD LR7 LR5 LR11 ; ADD LR14 LR5 LR11 ;;
SET LR9 CR0 ; DEC LR7 {{1 if p == 2 else 2}} ;;
conv_x:
SET LR3 CR0 ; LD.MULT.CYCLIC LR3 {{cr.weights}} LR0 ; BEQ LR8 CR0 conv_top ;;
{% macro stencil(top,left,label) %}
{{label}}:
{% set taps = [] %}
{% for ky in range(3) %}{% for kx in range(3) %}
{% if not (top and ky == 0 or left and kx == 0) %}{% set _ = taps.append((['LR7','LR6','LR14'][ky], kx,2*(ky*3+kx+1))) %}{% endif %}
{% endfor %}{% endfor %}
MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{cr.weights}} LR0 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; LD.MULT R0 {{taps[0][0]}} {{cr.aligned}} ; INC LR3 {{taps[0][2]-1}} ;;
LD.MULT.CYCLIC LR3 {{cr.weights}} LR0 ;;
{% for addr,kx,weight in taps %}
{% set last = loop.last %}{% set next = taps[loop.index] if not last else none %}
MULT.RC.VV LR0 {{'R0' if loop.index0 % 2 == 0 else 'R1'}} 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{cr.weights}} LR0 ;;
MULT.RC.VV LR0 {{'R0' if loop.index0 % 2 == 0 else 'R1'}} 0 LR0 {{full}} {{qi}} ; ACC.ADD
{%- if last %} ; INC LR4 1 ; INC LR9 1 ; ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR4 ; BLT.S LR9 LR12 conv_x
{%- else %} ; LD.MULT {{'R1' if loop.index0 % 2 == 0 else 'R0'}} {{next[0]}} {{cr.aligned}} ; INC LR3 {{next[2]-weight-1}}{% if kx < 2 %} ; ADD {{addr}} {{addr}} LR10{% endif %}{% endif %} ;;
{% if not last %}LD.MULT.CYCLIC LR3 {{cr.weights}} LR0 ;;{% endif %}
{% endfor %}
B conv_advance ;;
{% endmacro %}
BEQ LR9 CR0 conv_left ;;
{{stencil(false,false,'conv_mid')}}
{{stencil(false,true,'conv_left')}}
conv_top:
BEQ LR9 CR0 conv_top_left ;;
{{stencil(true,false,'conv_top_mid')}}
{{stencil(true,true,'conv_top_left')}}
conv_advance:
INC LR5 {{2//p}} ; INC LR8 1 ; BLT.S LR8 LR13 conv_y ;;
HALT ;;
{% else %}
{% if p > 1 %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
DEC LR5 1 ;;
{% if hybrid %}INC LR4 1 ; INC LR7 {{w}} ;;{% endif %}
{{integer('LR8',co*h-1)}}
SET LR9 CR0 ;;
INC LR9 {{p*w}} ;;
unpack:
{% if not hybrid %}BNE LR7 CR0 unpack_live ;;{% endif %}
LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ; INC LR5 1 ;;
unpack_live:
{{seq(2)}} ; SET LR10 {{cr.seqlo}} ;;
SET LR11 {{cr.seqhi}} ; ADDB LRD2 LR7 ;;
{% for j in range((w+7)//8) %}
{% set n = [8, w-8*j]|min %}
MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.RESHAPE LRD2 LRD10 {{8-n}}
{%- if j %} ; ADDBI LRD2 {{n}} ; ADDBI LRD10 {{n}}{% endif %}
{%- if loop.last %} ; ACTIVATE.QUANTIZE identity {{cr.ds_all}}.H {{qi}} {{cr.aligned}} LR4{% endif %} ;;
{% endfor %}
{% if hybrid %}
INC LR4 2 ; BLT.S LR4 LR8 unpack ;;
{% else %}
INC LR7 {{w}} ;;
BLT.S LR7 LR9 unpack_next ;;
SET LR7 CR0 ;;
unpack_next:
INC LR4 1 ; BLT.S LR4 LR8 unpack ;;
{% endif %}
{% endif %}

{# Spatial convolution. Slot 0 is the preceding row, 128 the center,
   and 256 the following row. Only misaligned packed rows need unpacking. #}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
INC LR1 128 ; INC LR2 128 ; SET LR3 CR0 ;;
INC LR2 128 ; DEC LR3 1 ; SET LR4 CR0 ;;
SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
SET LR11 CR0 ; SET LR12 CR1 ; SET LR13 CR0 ;;
INC LR9 {{(oy-1)*stride}} ; INC LR10 {{co-1}} ; INC LR11 {{co}} ;;
DEC LR7 1 ; DEC LR13 1 ;;
channel:
LD.MULT R0 LR7 {{cr.weights}} ; SET LR8 CR0 ; INC LR7 1 ;;
spatial_row:
{% set midbase = cr.in0 if hybrid or p == 1 else cr.aligned %}
{% set sidebase = cr.in0 if p == 1 else cr.aligned %}
LD.MULT.CYCLIC LR{{6 if hybrid else 5}} {{midbase}} LR1 ; SET LR14 LR5 ; BEQ LR8 CR0 top ;;
DEC LR14 1 ; LD.MULT.CYCLIC LR14 {{sidebase}} LR0 ; B top_ready ;;
top:
LD.MULT.CYCLIC LR11 {{cr.weights}} LR0 ;;
top_ready:
{% if (oy-1)*stride == h-1 %}
BEQ LR8 LR9 bottom ;;
{% endif %}
SET LR14 LR5 ;;
INC LR14 1 ; LD.MULT.CYCLIC LR14 {{sidebase}} LR2
{%- if (oy-1)*stride == h-1 %} ; B bottom_ready{% endif %} ;;
{% if (oy-1)*stride == h-1 %}
bottom:
LD.MULT.CYCLIC LR11 {{cr.weights}} LR2 ;;
bottom_ready:
{% endif %}
{% for d in range(digits) %}
MULT.EE LR15 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD{% if d == 0 %}.FIRST ; SET LR15 CR0{% else %} ; INC LR15 1{% endif %}{% if loop.last %} ; SET LR14 LR3{% endif %} ;;
{% endfor %}
{% for ky in range(3) %}
{% for kx in range(3) %}
{% for d in range(digits) %}
MULT.RC.VE LR14 LR15 0 {{['LR12','LR0','LR3'][kx]}} {{full}} {{qi}} ; ACC.ADD ; INC LR15 1
{%- if d == 0 and (ky or kx) %} ; INC LR14 {{126 if kx == 0 else 1}}{% endif %}
{%- if ky == 2 and kx == 2 and d == digits-1 %} ; ACTIVATE.QUANTIZE relu {{cr.ds_out}}.H {{qt}} {{cr.spatial}} LR13 ; INC LR13 1{% endif %} ;;
{% endfor %}
{% endfor %}
{% endfor %}
INC LR8 {{stride}} ; INC LR5 {{stride}}{% if hybrid %} ; INC LR6 1{% endif %} ; BLT.S LR8 LR9 spatial_row ;;
{% if h != oy*stride %}{% if h > oy*stride %}INC LR5 {{h-oy*stride}} ;;{% else %}DEC LR5 {{oy*stride-h}} ;;{% endif %}{% endif %}
INC LR4 1 ; BLT.S LR4 LR10 channel ;;

{# Two 8-lane scatters implement a blocked spatial-to-channel transpose.
   Intermediate rows use an unsigned format for the nonnegative values. #}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
SET LR5 CR0 ; SET LR6 CR0 ; SET LR12 CR0 ;;
SET LR13 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
INC LR12 {{ox*stride}} ; INC LR13 {{co}} ; INC LR14 {{oy-1}} ;;
INC LR15 {{oy}} ; DEC LR4 1 ;;
tile_y:
SET LR5 CR0 ;;
tile_x:
SET LR7 LR1 ; SET LR8 CR0 ;;
tile_c:
{% macro tile(n, label) %}
{% if n < 8 %}{{label}}:{% endif %}
{{seq(2,stride == 2)}} ; SET LR10 {{cr.seqlo}} ;;
SET LR11 {{cr.seqhi}} ;;
ADDB LRD2 LR5 ; LD.MULT.CYCLIC LR7 {{cr.spatial}} LR0 ;;
{% if n < 8 %}MULT.RC.VE LR0 CR0 0 LR0 {{full}} {{qt}} ; ACC.ADD.FIRST ;;
{% endif %}
{% for i in range(n) %}
MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qt}} ; ACC.RESHAPE LRD2 LRD10 0
{%- if i %} ; ADDBI LRD10 8{% endif %}
{%- if not loop.last %} ; LD.MULT.CYCLIC LR7 {{cr.spatial}} LR0 ; ADD LR7 LR7 LR15
{%- else %} ; ACTIVATE.QUANTIZE identity {{full}} {{qt}} {{cr.tiled}} LR4 ; INC LR4 1 ; INC LR8 {{n}}
{%- endif %} ;;
{% endfor %}
ADD LR7 LR7 LR15{% if n < 8 %} ; B tile_next{% endif %} ;;
{% endmacro %}
{% if co % 8 %}
SET LR9 LR8 ; INC LR9 {{co % 8}} ; BEQ LR9 LR13 tile_tail ;;
{% endif %}
{% if co >= 8 %}
{{tile(8,'tile_full')}}
BLT.S LR8 LR13 tile_c ;;
B tile_next ;;
{% endif %}
{% if co % 8 %}{{tile(co % 8,'tile_tail')}}{% endif %}
tile_next:
INC LR5 {{8*stride}} ;;
BLT.S LR5 LR12 tile_x ;;
INC LR1 1 ; BLT.S LR1 LR14 tile_y ;;

SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
SET LR6 CR0 ; SET LR7 CR0 ; SET LR15 CR0 ;;
SET LR12 CR0 ; SET LR13 CR0 ; INC LR15 {{cb-1}} ;;
INC LR12 {{ox}} ; INC LR13 8 ; DEC LR4 1 ;;
emit_y:
SET LR6 CR0 ;;
emit_tile:
SET LR5 CR0 ;;
emit_x:
{{seq(2,true)}} ; SET LR10 {{cr.seqlo}} ;;
{% if stride == 2 %}
{% for i in range(2) %}ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;{% endfor %}
{% endif %}
SET LR11 {{cr.seqhi}} ; ADDB LRD2 LR5 ; SET LR9 CR0 ;;
SET LR8 LR7 ; LD.MULT.CYCLIC LR8 {{cr.tiled}} LR0 ;;
{% if cb > 1 %}
MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qt}} ; ACC.RESHAPE LRD2 LRD10 0 ; LD.MULT.CYCLIC LR8 {{cr.tiled}} LR0 ; INC LR8 1 ; INC LR9 1 ;;
{% if cb > 2 %}
DEC LR15 1 ;;
emit_c:
MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qt}} ; ACC.RESHAPE LRD2 LRD10 0 ; ADDBI LRD10 8 ; LD.MULT.CYCLIC LR8 {{cr.tiled}} LR0 ; INC LR8 1 ; INC LR9 1 ; BLT.S LR9 LR15 emit_c ;;
INC LR15 1 ;;
{% endif %}
{% endif %}
MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qt}} ; ACC.RESHAPE LRD2 LRD10 0 ; ACTIVATE.QUANTIZE {{act_out0}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR4 1 ; INC LR5 1{% if cb > 1 %} ; ADDBI LRD10 8{% endif %} ;;
INC LR6 1 ;;
{% if xb > 1 %}
BLT.S LR5 LR13 emit_more ;;
INC LR7 {{cb}} ; BLT.S LR6 LR12 emit_tile ;;
B emit_next ;;
emit_more:
{% endif %}
BLT.S LR6 LR12 emit_x ;;
{% if ox % 8 or xb == 1 %}INC LR7 {{cb}} ;;{% endif %}
emit_next:
INC LR1 1 ; BLT.S LR1 LR14 emit_y ;;
HALT ;;
{% endif %}
