{% set q = 'CR13.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq=cr.qf_out0 ~ '.L' %}
{% set tiles=(rows+127)//128 %}
{% set full = 'CR15.L' %}
{% set tail = 'CR14.L' %}
{% set g = namespace(a=rows,b=channels) %}
{% for i in range(24) %}{% if g.b %}{% set t=g.a%g.b %}{% set g.a=g.b %}{% set g.b=t %}{% endif %}{% endfor %}
{% set b = namespace(a=g.a,b=128) %}
{% for i in range(12) %}{% if b.b %}{% set t=b.a%b.b %}{% set b.a=b.b %}{% set b.b=t %}{% endif %}{% endfor %}
{% set band=b.a %}
{% set period=channels//band %}
{% set tiled=rows%16==0 and band>=16 and period<=3 and out0_d0==4 and out0_d1%32==0 %}
{% set stage=26 + (rows//8)*(channels//8)*(1 if tiled else 0) %}
{% set ptr=namespace(n=0) %}
{% macro at(r,n) %}
SET {{r}} CR0 ;;
{% set hi=n//128 %}
{% if hi %}INC {{r}} {{hi}} ;;{% for k in range(7) %}ADD {{r}} {{r}} {{r}} ;;{% endfor %}{% endif %}
{% if n%128 %}INC {{r}} {{n%128}} ;;{% endif %}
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
INC LR11 {{channels//16}} ; INC LR7 {{band}} ;;
{% for p in range(period-1) %}
INC LR7 {{band}} ; BLT.S LR5 LR7 pack_phase{{p}} ;;
{% endfor %}
B pack_phase{{period-1}} ;;
{% for p in range(period) %}
pack_phase{{p}}:
SET LR2 LR12 ; SET LR3 LR13 ; {% if p*band>=128 %}INC LR6 1 ; {% endif %}LD.MULT R0 LR6 {{cr.in0}} ;;
SET LR0 LR12 ; SET LR1 LR13 ;;
ADDB LRD0 LR9 ;;
{% for c in range(16) %}
{% set ph=(p+c*(rows//band))%period %}
{% set nxt=(ph+rows//band)%period %}
{% set px=((p+(c-1)*(rows//band))%period*band)%128 if c else 0 %}
{% set shift=(ph*band)%128-px %}
{% set advance=2*((ph*band+rows)//channels)+(nxt*band)//128-(ph*band)//128 %}
{% if shift %}ADDBI LRD0 {{shift}} ; {% endif %}{% if c %}ADDBI LRD2 8 ; {% endif %}INC LR6 {{advance}} ; {% if not loop.last %}LD.MULT R0 LR6 {{cr.in0}} ; {% endif %}MULT.VE LR15 CR1 0 LR15 {{full}} {{iq}} ; ACC.RESHAPE LRD0 LRD2 0 {% if loop.last %}; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR10{% endif %} ;;
{% endfor %}
LD.MULT R0 LR10 {{cr.tmp}} ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.SUB ; INC LR10 1 ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR10 ;;
INC LR10 1 ; DEC LR11 1 ;;
BNE LR11 CR0 pack_continue{{(p+16*(rows//band))%period}} ;;
B pack_end ;;
{% endfor %}
{% for p in range(period) %}
pack_continue{{p}}:
{% if p*band>=128 %}DEC LR6 1 ; {% endif %}B pack_phase{{p}} ;;
{% endfor %}
pack_end:
INC LR5 8 ; INC LR9 8 ; DEC LR8 1 ;;
INC.MODP2 LR9 CR0 {{4 if band==16 else 5 if band==32 else 6 if band==64 else 7}} ; BLT.S LR5 CR11 pack_next ;;
SUB LR5 LR5 CR11 ; INC LR4 2 ;;
pack_next:
BNE LR8 CR0 pack_tile ;;
{% endmacro %}
{% macro unpack(h,p) %}
SET LR0 LR12 ; SET LR1 LR13 ; SET LR10 LR4 ;;
{% for i in range(3) %}ADD LR0 LR0 LR0 ; ADD LR1 LR1 LR1 ;;{% endfor %}
ADDB LRD0 LR5 ; SET LR2 LR12 ; SET LR3 LR13 ;;
{% if 16*h+p %}INC LR10 {{16*h+p}} ; {% endif %}LD.MULT R0 LR10 {{cr.tmp}} ; SET LR7 CR0 ;;
{% set blocks=8 if h==0 else (channels-128)//16 %}
{% if blocks>1 %}INC LR7 {{blocks-1}} ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 ;;
B unpack_high{{h}}_{{p}} ;;
unpack_low{{h}}_{{p}}:
ADDBI LRD0 -64 ; ADDBI LRD2 8 ; DEC LR7 1 ; MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 ;;
unpack_high{{h}}_{{p}}:
ADDBI LRD0 64 ; ADDBI LRD2 8 ; INC LR10 2 ; LD.MULT R0 LR10 {{cr.tmp}} ; MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 ; BNE LR7 CR0 unpack_low{{h}}_{{p}} ;;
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
{% if tiled %}INC LR4 26 ; {{at('LR11',stage-2)}}
{% else %}{{at('LR15',stage-2)}} SET LR13 LR12 ;;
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
{{save(21,full,3)}}
{% for i in range(3) %}
{{cy('LR0',21+i)}}
{{load('R0',19)}}MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD{% if i==0 %}.FIRST{% endif %} ; {{seek(20)}}LD.MULT R0 LR1 {{cr.tmp}} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{full}} {{q}} ; ACC.ADD ;;
{% endfor %}
{% for i in range(3) %}{{load('R0',h+2*i,cr.beta)}}{{v()}} ;;{% endfor %}
{% set dst='LR11' if tiled else 'LR15' %}
INC {{dst}} 2 ; ACTIVATE.QUANTIZE identity {{full if h==0 else tail}} {{q}} {{cr.tmp}} {{dst}} ;;
LD.MULT R0 {{dst}} {{cr.tmp}} ;;
{{v('SUB')}} ; INC {{dst}} 1 ; ACTIVATE.QUANTIZE identity {{full if h==0 else tail}} {{oq}} {{cr.tmp}} {{dst}} ;;
DEC {{dst}} 1 ;;
{% endfor %}
{# Walk logical rows in order, returning to the next interleaved input stream. #}
DEC LR8 1 ; DEC LR14 1 ; INC LR5 {{in0_d0}} ;;
BEQ LR8 CR0 next_stream ;;
{% if tiled %}
BLT.S LR5 CR14.H no_wrap ;;
DEC LR5 8 ; INC LR4 {{channels//8}} ;;
{% else %}
BLT.S LR5 CR11 no_wrap ;;
SUB LR5 LR5 CR11 ; INC LR4 2 ;;
{% endif %}
no_wrap:
B row_loop ;;
next_stream:
INC LR9 1 ; SET LR4 CR0 ; SET LR8 CR10 ;;
{% if tiled %}INC LR4 26 ; {% endif %}SET LR5 LR9 ; BNE LR14 CR0 row_loop ;;
{% if tiled %}
{# Transpose 16 tokens by 8 channels at a time. Intermediate rows hold
   eight groups of 16 tokens; a second scatter interleaves the batches. #}
{% set middle=stage+4*rows %}
{% set groups=out0_d1//16 %}
{% set stride=channels//4 %}
{% set tiles=(rows+127)//128 %}
{% set oq=cr.qf_out0 ~ '.L' %}
SET LR15 CR0 ;;
{{at('LR4',stage)}}{{at('LR8',middle)}}{{at('LR9',rows//16)}}
transpose_tile:
SET LR5 CR0 ; SET LR10 CR0 ; SET LR11 LR4 ;;
transpose_band:
{% for p in range(2) %}
SET LR0 LR12 ; SET LR1 LR13 ; SET LR2 LR12 ;;
SET LR3 LR13 ; SET LR6 LR11 ; ADDB LRD0 LR5 ;;
{% for i in range(4) %}ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;{% endfor %}
{% if p %}INC LR6 1 ;;{% endif %}
{{at('LR7',15)}} LD.MULT R0 LR6 {{cr.tmp}} ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{oq if p else q}} ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR6 4 ; LD.MULT R0 LR6 {{cr.tmp}} ;;
transpose_copy{{p}}:
MULT.VE LR15 CR1 0 LR15 {{full}} {{oq if p else q}} ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD2 1 ; INC LR6 4 ; LD.MULT R0 LR6 {{cr.tmp}} ; DEC LR7 1 ; BNE LR7 CR1 transpose_copy{{p}} ;;
{% if not p %}
ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR8 ; LD.MULT R1 LR8 {{cr.tmp}} ;;
LD.MULT R0 LR8 {{cr.tmp}} ; SET LR7 CR1 ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR7 ;;
{% else %}
SET LR7 CR1 ; LD.MULT R0 LR7 {{cr.tmp}} ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR8 ;;
{% endif %}
INC LR8 1 ;;
{% endfor %}
INC LR5 8 ; INC LR10 8 ;;
{% if channels >128 %}
{{at('LR7',128)}}BNE LR5 LR7 transpose_band_next ;;
SET LR5 CR0 ; INC LR11 2 ;;
transpose_band_next:
{% endif %}
BLT.S LR10 CR11 transpose_band ;;
INC LR4 64 ; DEC LR9 1 ;;
BNE LR9 CR0 transpose_tile ;;

{# Reload by channel. The group stride selects 16 tokens of one batch,
   and the destination list puts that batch in every fourth lane. #}
{{at('LR4',middle)}}{{at('LR8',0)}}{{at('LR9',channels)}}
SET LR5 CR0 ;;
{{at('LR14',128)}}
transpose_channel:
SET LR10 LR4 ;;
{{at('LR11',tiles)}}
transpose_out_tile:
{% for p in range(2) %}
SET LR2 LR12 ; SET LR3 LR13 ; SET LR6 LR10 ;;
SET LR0 LR12 ; SET LR1 LR13 ;;
ADDB LRD0 LR5 ;;
{% for i in range(2) %}ADD LR2 LR2 LR2 ; ADD LR3 LR3 LR3 ;;{% endfor %}
MULT.VE LR15 CR0 0 LR15 {{full}} {{q}} ; ACC.ADD.FIRST ; {% if p %}INC LR6 1 ;{% endif %}LD.MULT R0 LR6 {{cr.tmp}} ;;
{% for d in range(out0_d0) %}
{% for half in range(2) %}
{% if d or half %}ADDBI LRD0 -8 ; ADDBI LRD2 {{32 if half else -95}} ; {% endif %}MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 ;;
{% set step=stride if not half else (groups-1)*stride if d+1<out0_d0 else 0 %}
{% for k in range(255,step,255) %}INC LR6 {{[255,step-k]|min}} ;;{% endfor %}
ADDBI LRD0 8 ; ADDBI LRD2 32 ; MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.RESHAPE LRD0 LRD2 0 {% if step %}; INC LR6 {{[255,step]|min}} ; LD.MULT R0 LR6 {{cr.tmp}}{% endif %} ;;
{% endfor %}
{% endfor %}
{% if not p %}
ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR15 ;;
LD.MULT R0 LR15 {{cr.tmp}} ; SET LR7 CR1 ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR7 ;;
{% else %}
LD.MULT R0 LR15 {{cr.tmp}} ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR7 {{cr.tmp}} ;;
MULT.VE LR15 CR1 0 LR15 {{full}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{'CR14.H' if rows<128 else full}} {{oq}} {{cr.out0}} LR8 ;;
{% endif %}
{% endfor %}
{{offset('LR10',2*stride)}}INC LR8 1 ; DEC LR11 1 ;;
BNE LR11 CR0 transpose_out_tile ;;
INC LR5 16 ; DEC LR9 1 ;;
BNE LR5 LR14 transpose_next ;;
SET LR5 CR0 ; INC LR4 2 ;;
transpose_next:
BNE LR9 CR0 transpose_channel ;;
{% else %}
{# Scalar scatter for shapes without a full 32-token transpose tile. #}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
SET LR9 CR0 ; SET LR10 CR0 ; SET LR7 CR0 ;;
{{at('LR5',4*out0_d1)}}{{at('LR6',128)}}{{at('LR14',[32,out0_d1]|min - 1)}}
scalar_channel:
{{at('LR15',stage)}}
ADD LR15 LR15 LR9 ; SET LR4 CR0 ;;
scalar_outer:
{% for piece in range(2) %}
SET LR2 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
MULT.VE LR7 CR0 0 LR7 {{full}} {{q}} ; ACC.ADD.FIRST ;;
SET LR12 LR15 ;;
{% if piece %}INC LR12 1 ;;{% endif %}
scalar_group{{piece}}:
SET LR13 LR12 ;;
LD.MULT R0 LR13 {{cr.tmp}} ;;
{% for d in range(out0_d0) %}
MULT.VE LR7 CR1 0 LR7 {{full}} {{oq if piece else q}} ; ACC.RESHAPE LRD0 LRD2 7{% if d %} ; ADDBI LRD2 1{% endif %}{% if not loop.last %} ; ADD LR13 LR13 LR5 ; LD.MULT R0 LR13 {{cr.tmp}}{% endif %} ;;
{% endfor %}
ADDBI LRD2 1 ; INC LR12 4 ; INC LR11 1 ; BLT.S LR11 LR14 scalar_group{{piece}} ;;
{% if not piece %}
ACTIVATE.QUANTIZE identity {{full}} {{q}} {{cr.tmp}} LR7 ;;
LD.MULT R0 LR7 {{cr.tmp}} ; SET LR13 CR1 ;;
MULT.VE LR7 CR1 0 LR7 {{full}} {{q}} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{full}} {{oq}} {{cr.tmp}} LR13 ;;
{% else %}
LD.MULT R0 LR7 {{cr.tmp}} ; SET LR13 CR1 ;;
MULT.VE LR7 CR1 0 LR7 {{full}} {{q}} ; ACC.ADD ; LD.MULT R0 LR13 {{cr.tmp}} ;;
MULT.VE LR7 CR1 0 LR7 {{full}} {{oq}} ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{'CR14.H' if rows<128 else full}} {{oq}} {{cr.out0}} LR10 ;;
{% endif %}
{% endfor %}
INC LR10 1 ; INC LR15 128 ; INC LR4 1 ;;
{% if rows > 128 %}{{at('LR13',tiles)}} BLT.S LR4 LR13 scalar_outer ;;{% endif %}
ADDBI LRD0 1 ; INC LR8 1 ;;
BNE LR8 LR6 scalar_no_wrap ;;
SET LR0 CR0 ; SET LR1 CR0 ; INC LR9 2 ;;
scalar_no_wrap:
BLT.S LR8 CR11 scalar_channel ;;
{% endif %}
HALT ;;
