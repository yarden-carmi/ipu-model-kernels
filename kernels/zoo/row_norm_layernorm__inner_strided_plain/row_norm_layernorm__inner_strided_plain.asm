{% set q = 'CR13.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = 'CR15.L' %}
{% set tail = 'CR14.L' %}
{% set g = namespace(a=rows,b=channels) %}
{% for i in range(24) %}{% if g.b %}{% set t=g.a%g.b %}{% set g.a=g.b %}{% set g.b=t %}{% endif %}{% endfor %}
{% set b = namespace(a=g.a,b=128) %}
{% for i in range(12) %}{% if b.b %}{% set t=b.a%b.b %}{% set b.a=b.b %}{% set b.b=t %}{% endif %}{% endfor %}
{% set band=b.a %}
{% set period=channels//band %}
{% set tiled=period==9 and band==16 and rows%channels==16 %}
{% set ptr=namespace(n=0) %}
{% macro at(r,n) %}
SET {{r}} CR0 ;;
{% for k in range(0,n,255) %}INC {{r}} {{ [n-k,255]|min }} ;;{% endfor %}
{% endmacro %}
{% macro offset(r,d) %}
{% for k in range(0,d|abs,255) %}{{'INC' if d>0 else 'DEC'}} {{r}} {{[(d|abs)-k,255]|min}} ; {% endfor %}
{% endmacro %}
{% macro gather(h,n) %}
{% set start=(128*h+n-1)*rows %}
{% set stride=start//channels*2 %}
SET LR10 LR4 ; SET LR6 LR5 ; SET LR7 CR0 ;;
{% for k in range(0,stride,255) %}INC LR10 {{[stride-k,255]|min}} ;;{% endfor %}
{% if start%channels %}
INC LR6 {{start%channels}} ;;
BLT.S LR6 CR11 g{{h}}_ready ;;
SUB LR6 LR6 CR11 ; INC LR10 2 ;;
{% endif %}
g{{h}}_ready:
SET LR3 {{'LR13' if h==0 else 'LR11'}} ; SET LR2 CR0 ;;
{% for p in range(period) %}
INC LR7 {{band}} ;;
BLT.S LR6 LR7 g{{h}}_load{{p}} ;;
{% endfor %}
{% for p in range(period) %}
g{{h}}_load{{p}}:
{{offset('LR6',((p+rows//band)%period-p)*band)}}{% if p*band>=128 %}INC LR10 1 ; {% endif %}LD.MULT {{'R1' if p*band>=128 else 'R0'}} LR10 {{cr.in0}} ; B g{{h}}_p{{p}} ;;
{% endfor %}
{% set seq=namespace(order=[]) %}
{% for root in range(period) %}
{% set orbit=namespace(p=root) %}
{% for i in range(period) %}{% if orbit.p not in seq.order %}{% set seq.order=seq.order+[orbit.p] %}{% set orbit.p=(orbit.p-rows//band)%period %}{% endif %}{% endfor %}
{% endfor %}
{% for p in seq.order %}
{% set nxt=(p-rows//band)%period %}
{% set prev=(p+rows//band)%period %}
{% set advance=2*((p*band-rows)//channels)+(nxt*band)//128-(p*band)//128 %}
g{{h}}_p{{p}}:
{{offset('LR10',advance)}}{{offset('LR6',(p-prev)*band)}}ADDBI LRD2 -1 ; LD.MULT {{'R1' if nxt*band>=128 else 'R0'}} LR10 {{cr.in0}} ; MULT.EE LR6 CR1 0 LR0 {{full}} {{iq}} ; ACC.RESHAPE LRD0 LRD2 7 ; BEQ LR3 LR12 g{{h}}_last{{nxt}} ;;
{% if loop.last or seq.order[loop.index]!=nxt %}B g{{h}}_p{{nxt}} ;;{% endif %}
{% endfor %}
{% for p in range(period) %}
g{{h}}_last{{p}}:
{{offset('LR6',(p-(p+rows//band)%period)*band)}}B g{{h}}_last ;;
{% endfor %}
g{{h}}_last:
ADDBI LRD2 -1 ; MULT.EE LR6 CR1 0 LR0 {{full}} {{iq}} ; ACC.RESHAPE LRD0 LRD2 7 ;;
SET LR1 CR0 ;;
{% set ptr.n=0 %}
{{save(2*h,full if h==0 else tail)}}
{% endmacro %}
{% macro seek(n) %}
{{offset('LR1',n-ptr.n)}}{% set ptr.n=n %}
{% endmacro %}
{% macro load(r,n,base=cr.tmp) %}
{{seek(n)}}LD.MULT {{r}} LR1 {{base}} ;;
{% endmacro %}
{% macro cy(slot,n,base=cr.tmp) %}
{{seek(n)}}LD.MULT.CYCLIC LR1 {{base}} {{slot}} ;;
{% endmacro %}
{% macro v(op='ADD',fmt=q,scalar='CR1') %}
MULT.VE LR0 {{scalar}} 0 LR0 {{full}} {{fmt}} ; ACC.{{op}}
{% endmacro %}
{% macro save(n,ds=full,pieces=2) %}
{{seek(n)}}ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
{% for k in range(pieces-1) %}
LD.MULT R0 LR1 {{cr.tmp}} ;;
{{v('SUB')}} ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
{% endfor %}
{% set ptr.n=n+pieces-1 %}
{% endmacro %}
{% macro mac(slot,op='ADD',arg='R0') %}
MULT.RC.VV {{slot}} {{arg}} 0 LR0 {{full}} {{q}} ; ACC.{{op}} ;;
{% endmacro %}
{% macro pack() %}
{{at('LR10',26)}}
{{at('LR8',rows//8)}}
SET LR4 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
pack_tile:
SET LR6 LR4 ; SET LR7 CR0 ; SET LR15 CR0 ;;
SET LR11 CR0 ;;
INC LR11 9 ; INC LR7 16 ;;
{% for p in range(8) %}
INC LR7 16 ; BLT.S LR5 LR7 pack_phase{{p}} ;;
{% endfor %}
INC LR6 1 ; B pack_phase8 ;;
{% for p in range(9) %}
pack_phase{{p}}:
SET LR2 LR12 ; SET LR3 LR13 ; LD.MULT R0 LR6 {{cr.in0}} ;;
SET LR0 LR12 ; SET LR1 LR13 ;;
ADDB LRD0 LR9 ;;
{% for c in range(16) %}
{% set ph=(p+c)%9 %}
{% set px=((p+c-1)%9*16)%128 if c else 0 %}
{% set shift=(ph*16)%128-px %}
{% set advance=2*((ph*16+rows)//channels)+(1 if ph==7 else 0)-(1 if ph==8 else 0) %}
{% if shift %}ADDBI LRD0 {{shift}} ; {% endif %}{% if c %}ADDBI LRD2 8 ; {% endif %}INC LR6 {{advance}} ; {% if not loop.last %}LD.MULT R0 LR6 {{cr.in0}} ; {% endif %}MULT.VE LR15 CR1 0 LR15 {{full}} {{iq}} ; ACC.RESHAPE LRD0 LRD2 0 {% if loop.last %}; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR10{% endif %} ;;
{% endfor %}
LD.MULT R0 LR10 {{cr.tmp}} ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.SUB ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR10 ;;
INC LR10 1 ; DEC LR11 1 ;;
BNE LR11 CR0 pack_phase{{(p+16)%9}} ;;
B pack_end ;;
{% endfor %}
pack_end:
INC LR5 8 ; INC LR9 8 ; DEC LR8 1 ;;
INC.MODP2 LR9 CR0 4 ; BLT.S LR5 CR11 pack_next ;;
SUB LR5 LR5 CR11 ; INC LR4 2 ;;
pack_next:
BNE LR8 CR0 pack_tile ;;
{% endmacro %}
{% macro unpack(h,p) %}
SET LR0 LR12 ; SET LR1 LR13 ; SET LR10 LR4 ;;
{% for i in range(3) %}ADD LR0 LR0 LR0 ; ADD LR1 LR1 LR1 ;;{% endfor %}
ADDB LRD0 LR5 ; SET LR2 LR12 ; SET LR3 LR13 ;;
{% if 16*h+p %}INC LR10 {{16*h+p}} ; {% endif %}LD.MULT R0 LR10 {{cr.tmp}} ; SET LR7 CR0 ;;
{% if h==0 %}INC LR7 7 ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 ;;
B unpack_high{{p}} ;;
unpack_low{{p}}:
ADDBI LRD0 -64 ; ADDBI LRD2 8 ; DEC LR7 1 ; MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 ;;
unpack_high{{p}}:
ADDBI LRD0 64 ; ADDBI LRD2 8 ; INC LR10 2 ; LD.MULT R0 LR10 {{cr.tmp}} ; MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 ; BNE LR7 CR0 unpack_low{{p}} ;;
{% else %}
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 ;;
ADDBI LRD0 64 ; ADDBI LRD2 8 ; MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 ;;
{% endif %}
{% set ds=full if h==0 else tail %}
SET LR1 CR0 ;;
{% if p==0 %}
{% if h %}INC LR1 2 ; {% endif %}ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
LD.MULT R0 LR1 {{cr.tmp}} ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.SUB ; INC LR1 {{23-2*h}} ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
{% else %}
INC LR1 23 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.ADD ; DEC LR1 {{22-2*h}} ; ACTIVATE.QUANTIZE identity {{ds}} {{q}} {{cr.tmp}} LR1 ;;
{% endif %}
{% endmacro %}
SET LR0 CR0 ;;
{% for i in range(5) %}{% if i %}INC LR0 1 ; {% endif %}LD.LUT {{i}} {{cr.lut_rsqrt}} LR0 ;;{% endfor %}
{% if tiled %}{{pack()}}{% endif %}
SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
SET LR9 CR0 ; SET LR15 CR0 ; SET LR8 CR10 ;;
{% if tiled %}INC LR4 26 ; SET LR11 CR0 ;;
DEC LR11 1 ;;
{% else %}DEC LR15 1 ; SET LR13 LR12 ;;
{% for i in range(6) %}ADD LR13 LR13 LR13 ;;{% endfor %}{% endif %}
row_loop:
{% if tiled %}
{# Keep a fixed zero register for the lane selector while unpacking. #}
{% for h in range(2) %}{% for p in range(2) %}{{unpack(h,p)}}{% endfor %}{% endfor %}
SET LR0 CR0 ;;
{% set ptr.n=3 %}
{% else %}
{{gather(0,128)}}{{gather(1,channels-128)}}
{% endif %}

{# Sum both pieces of each input chunk, scaling the sum in the reduction. #}
{% for p in range(2) %}
{{cy('LR0',p,cr.scalars)}}
{% for i in range(4) %}
{{load('R0',i)}}
MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; AGG.SUM{% if p==0 and i==0 %}.FIRST{% endif %} LR0 {{full}} ;;
{% endfor %}{% endfor %}
{{save(4,'CR13.L')}}
{% for h in range(2) %}
{{load('R0',2*h)}}{{v('ADD.FIRST')}} ;;
{{load('R0',2*h+1)}}{{v()}} ;;
{% for p in range(2) %}{{load('R0',4+p)}}MULT.EE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.SUB ;;{% endfor %}
{{save(6+2*h,full if h==0 else tail)}}
{% endfor %}

{% for h in range(2) %}
{{cy('LR0',6+2*h)}}
MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; AGG.SUM{% if h==0 %}.FIRST{% endif %} LR0 {{full}} ;;
{{load('R0',7+2*h)}}
{% for i in range(2) %}MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ;;{% endfor %}
{{cy('LR0',7+2*h)}}
MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ;;
{% endfor %}
{{load('R0',6,cr.gamma)}}{{v()}} ;;
{{load('R0',7,cr.gamma)}}{{v()}} ;;
{{seek(12)}}ACTIVATE.QUANTIZE rsqrt CR13.L {{q}} {{cr.tmp}} LR1 ;;
{{save(10,'CR13.L')}}
{# Refine the reciprocal square root: s + s*(1 - v*s*s)/2. #}
{{cy('LR0',12)}}
MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ;;
{{save(13,'CR13.L')}}
{% for i in range(2) %}
{{cy('LR0',10+i)}}
{% for j in range(2) %}{{load('R0',13+j)}}{{mac('LR0','ADD.FIRST' if i==0 and j==0 else 'ADD')}}{% endfor %}
{% endfor %}
{{save(15,'CR13.L')}}
{{load('R0',2,cr.scalars)}}{{v('ADD.FIRST')}} ;;
{% for i in range(2) %}{{load('R0',15+i)}}{{v('SUB')}} ;;{% endfor %}
{{save(17,'CR13.L')}}
{{cy('LR0',12)}}
{{load('R0',3,cr.scalars)}}{{mac('LR0','ADD.FIRST')}}
{{save(23,'CR13.L',1)}}
{{cy('LR0',23)}}
{{load('R0',17)}}{{mac('LR0','ADD.FIRST')}}
{{load('R0',18)}}{{mac('LR0')}}
{{load('R0',12)}}{{v()}} ;;
{{save(19,'CR13.L')}}

{% for h in range(2) %}
{% for i in range(3) %}
{{cy('LR0',h+2*i,cr.gamma)}}
{% for j in range(2) %}
{{load('R0',6+2*h+j)}}{{mac('LR0','ADD.FIRST' if i==0 and j==0 else 'ADD')}}
{% endfor %}{% endfor %}
{{save(21)}}
{% for i in range(2) %}
{{cy('LR0',21+i)}}
{% for j in range(2) %}{{load('R0',19+j)}}MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if i==0 and j==0 %}.FIRST{% endif %} ;;{% endfor %}
{% endfor %}
{% for i in range(3) %}{{load('R0',h+2*i,cr.beta)}}{{v(fmt=iq)}} ;;{% endfor %}
INC {{'LR11' if tiled else 'LR15'}} 1 ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{full if h==0 else tail}} {{cr.qf_out0}}.L {{cr.out0}} {{'LR11' if tiled else 'LR15'}} ;;
{% endfor %}
{# Walk logical rows in order, returning to the next interleaved input stream. #}
DEC LR8 1 ; DEC LR14 1 ; INC LR5 {{in0_d0}} ;;
BEQ LR8 CR0 next_stream ;;
{% if tiled %}
BLT.S LR5 CR14.H no_wrap ;;
DEC LR5 8 ; INC LR4 18 ;;
{% else %}
BLT.S LR5 CR11 no_wrap ;;
SUB LR5 LR5 CR11 ; INC LR4 2 ;;
{% endif %}
no_wrap:
B row_loop ;;
next_stream:
INC LR9 1 ; SET LR4 CR0 ; SET LR8 CR10 ;;
{% if tiled %}INC LR4 26 ; {% endif %}SET LR5 LR9 ; BNE LR14 CR0 row_loop ;;
HALT ;;
