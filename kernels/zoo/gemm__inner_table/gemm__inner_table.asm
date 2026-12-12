{% set f = cr.full_tail ~ '.L' %}
{% set t = cr.full_tail ~ '.H' %}
{% set s = cr.scalar ~ '.L' %}
{% set q = cr.scalar ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.output_formats ~ '.L' %}
{% set aq = cr.output_formats ~ '.H' %}
{% macro imm(r,n) %}
SET {{r}} CR0 ;;
{% if n %}INC {{r}} {{n}} ;;{% endif %}
{% endmacro %}
{% macro lut(base) %}
SET LR1 CR0 ;;
{% for i in range(5) %}LD.LUT {{i}} {{base}} LR1 ;; INC LR1 1 ;;{% endfor %}
{% endmacro %}
{% macro ld(p,base=cr.tmp) %}LD.MULT R0 {{p}} {{base}} ;;{% endmacro %}
{% macro cy(p,slot='LR0',base=cr.tmp) %}LD.MULT.CYCLIC {{p}} {{base}} {{slot}} ;;{% endmacro %}
{% macro v(op,fmt=q,ds=f,src='CR1') %}MULT.VE LR0 {{src}} 0 LR0 {{ds}} {{fmt}} ; ACC.{{op}} ;;{% endmacro %}
{% macro vv(op,slot='LR0',ds=f) %}MULT.RC.VV {{slot}} R0 0 LR0 {{ds}} {{q}} ; ACC.{{op}} ;;{% endmacro %}
{% macro store(p,ds=f,act='identity',fmt=q,base=cr.tmp) %}ACTIVATE.QUANTIZE {{act}} {{ds}} {{fmt}} {{base}} {{p}} ;;{% endmacro %}
{% macro split(p,ds=f) %}
{{store(p,ds)}} {{ld(p)}} {{v('SUB',q,ds)}} INC {{p}} 1 ;; {{store(p,ds)}}
{% endmacro %}
{% macro sum(first=false) %}
{{ld('LR5')}}
MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{f}} ; ADD LR1 LR5 {{cr.no}} ;;
{{ld('LR1')}}
MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ; INC LR5 1 ; DEC LR6 1 ;;
{% endmacro %}
{% macro center(ds) %}
{{ld('LR5')}} {{v('ADD.FIRST',q,ds)}}
ADD LR1 LR5 {{cr.no}} ;; {{ld('LR1')}} {{v('ADD',q,ds)}}
SET LR1 CR0 ;;
{% for p in range(2) %}
{{ld('LR1')}} MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.SUB ; INC LR1 1 ;;
{% endfor %}
{{split('LR7',ds)}} INC LR7 1 ; INC LR5 1 ;;
{% endmacro %}
{% macro squares(first=false) %}
{{cy('LR7')}}
MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{f}} ; INC LR7 1 ;;
{{ld('LR7')}}
{% for i in range(2) %}MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ;;{% endfor %}
{{cy('LR7')}} MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ; INC LR7 1 ; DEC LR6 1 ;;
{% endmacro %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
SET LR14 CR0 ; INC LR2 128 ;;
{{imm('LR1',8)}} {{ld('LR1',cr.controls)}} {{v('ADD.FIRST')}}
{{imm('LR1',14)}} {{store('LR1',f,'identity',aq)}}
sample:
{{lut(cr.lut)}}
SET LR3 CR0 ; SET LR4 CR0 ; SET LR9 {{cr.no}} ;;
INC LR4 16 ;;
tile:
{% for p in range(3) %}
{{ld('LR3',cr.w)}} {{v('ADD.FIRST' if p == 0 else 'ADD',iq)}} INC LR3 1 ;;
{% endfor %}
SET LR5 LR8 ; SET LR6 {{cr.ki}} ;;
SET LR10 CR0 ;; INC LR10 125 ;;
chunk:
DEC LR6 1 ; SET LR7 CR0 ; LD.MULT R0 LR5 {{cr.in0}} ;;
INC LR5 1 ; DEC LR7 1 ;;
{% if s0_k % 128 %}
BNE LR6 CR0 chunk_ready ;;
{{imm('LR10',max(0,s0_k % 128 - 3))}}
chunk_ready:
{% endif %}
DEC LR3 1 ;;
LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1 ;;
{% if s0_k % 128 == 1 %}BEQ LR6 CR0 last_lane ;;{% endif %}
{% if s0_k % 128 == 2 %}BEQ LR6 CR0 penultimate_lane ;;{% endif %}
lane:
{% macro mac(next=false,branch='') %}
MULT.RC.VE LR0 LR7 0 LR0 {{f}} {{iq}} ; ACC.ADD ; INC LR7 1{% if next %} ; LD.MULT.CYCLIC LR3 {{cr.w}} LR0 ; INC LR3 1{% endif %}{{branch}} ;;
{% endmacro %}
{{mac(true, ' ; BLT.S LR7 LR10 lane')}}
{% if s0_k % 128 == 2 %}penultimate_lane:{% endif %}
{% if s0_k % 128 == 2 %}BNE LR6 CR0 last_lane ;; {{mac(true)}}{% endif %}
{% if s0_k % 128 == 1 or s0_k % 128 == 2 %}last_lane:{% endif %}
{{mac()}}
INC LR3 1 ;;
BNE LR6 CR0 chunk ;;
DEC LR9 1 ;;
{% macro gelu(ds,label) %}
{# GELU(x) = relu(x) + GELU(-abs(x)); the LUT term has a small range. #}
{{imm('LR1',6)}} {{split('LR1',ds)}}
DEC LR1 1 ;; {{ld('LR1')}} {{v('ADD')}}
{{v('MAX',q,ds,'CR0')}}
{{imm('LR1',12)}} {{split('LR1',ds)}}
{{imm('LR1',6)}}
{% for i in range(2) %}{{ld('LR1')}} {{v('ADD.FIRST' if i == 0 else 'ADD',q,ds)}} INC LR1 1 ;;{% endfor %}
INC LR1 4 ;;
{% for i in range(2) %}{{ld('LR1')}} {{v('SUB',q,ds)}} {{v('SUB',q,ds)}} INC LR1 1 ;;{% endfor %}
{{imm('LR1',4)}} {{ld('LR1',cr.controls)}} {{v('MAX',q,ds)}}
{{imm('LR10',16)}}
{% for i in range(4) %}ADD LR10 LR10 {{cr.no}} ;;{% endfor %}
SET LR11 LR10 ;;
{{imm('LR1',6)}} {{ld('LR1',cr.controls)}}
{{v('ADD')}} {{store('LR10',ds,'generic',aq)}}
INC LR1 1 ;; {{ld('LR1',cr.controls)}}
{# Sixteen evenly spaced LUT samples stagger quantization over the same interval. #}
ADD LR12 LR10 CR1 ;; INC LR12 13 ;;
{{label}}_sample:
MULT.VE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR10 1 ; ACTIVATE.QUANTIZE generic {{ds}} {{aq}} {{cr.tmp}} LR10 ; BLT.S LR10 LR12 {{label}}_sample ;;
{{imm('LR1',14)}} {{cy('LR1')}}
{{ld('LR11')}} MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{aq}} ; ACC.ADD.FIRST ;;
{{label}}_sum:
INC LR11 1 ; LD.MULT R0 LR11 {{cr.tmp}} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{aq}} ; ACC.ADD ; BLT.S LR11 LR10 {{label}}_sum ;;
{{imm('LR1',12)}}
{% for i in range(2) %}{{ld('LR1')}} {{v('ADD',q,ds)}} INC LR1 1 ;;{% endfor %}
{{store('LR4',ds,'identity',q)}}
{{ld('LR4')}} {{v('SUB',q,ds)}} ADD LR1 LR4 {{cr.no}} ;; {{store('LR1',ds)}}
{% endmacro %}
{% if s0_n % 128 %}BEQ LR9 CR0 gelu_tail ;;{% endif %}
{{gelu(f,'gelu_full')}}
INC LR4 1 ; BNE LR9 CR0 tile ;;
{% if s0_n % 128 %}B gelu_done ;;
gelu_tail:
{{gelu(t,'gelu_last')}}
INC LR4 1 ;;
gelu_done:
{% endif %}
SET LR8 LR5 ;;
ADD LR4 LR4 {{cr.no}} ;;
{{lut(cr.lut_rsqrt)}}
{{imm('LR5',16)}} SET LR6 {{cr.no}} ;;
{{sum(true)}} BEQ LR6 CR0 mean ;;
sum_more:
{{sum()}} BNE LR6 CR0 sum_more ;;
mean:
{{imm('LR1',2)}} {{split('LR1',s)}}
{{cy('LR0','LR0',cr.controls)}}
SET LR1 CR1 ;; {{cy('LR1','LR2',cr.controls)}} INC LR1 1 ;;
{% for p in range(2) %}
{{ld('LR1')}} {{vv('ADD.FIRST' if p == 0 else 'ADD','LR0',s)}} {{vv('ADD','LR2',s)}} INC LR1 1 ;;
{% endfor %}
SET LR1 CR0 ;; {{split('LR1',s)}}
{{imm('LR5',16)}} SET LR7 LR4 ; SET LR6 {{cr.no}} ;;
DEC LR6 1 ;;
BEQ LR6 CR0 center_tail ;;
center_more:
{{center(f)}} DEC LR6 1 ;; BNE LR6 CR0 center_more ;;
center_tail:
{{center(t)}}
SET LR7 LR4 ; SET LR6 {{cr.no}} ;;
{{squares(true)}} BEQ LR6 CR0 variance ;;
square_more:
{{squares()}} BNE LR6 CR0 square_more ;;
variance:
{{imm('LR1',2)}} {{ld('LR1',cr.controls)}}
MULT.VE LR0 CR1 0 LR0 {{s}} {{q}} ; ACC.ADD ; INC LR1 2 ; ACTIVATE.QUANTIZE rsqrt {{s}} {{q}} {{cr.tmp}} LR1 ;;
{{imm('LR1',2)}} {{split('LR1',s)}}
{# Refine the reciprocal square root using v in slots 2 and 3. #}
{% macro refine() %}
{{imm('LR1',4)}} {{cy('LR1')}} INC LR1 1 ;; {{ld('LR1')}}
MULT.RC.VS LR0 0 LR0 {{s}} {{q}} ; ACC.ADD.FIRST ;;
{% for p in range(2) %}{{vv('ADD','LR0',s)}}{% endfor %}
{{cy('LR1')}} MULT.RC.VS LR0 0 LR0 {{s}} {{q}} ; ACC.ADD ;;
INC LR1 1 ;; {{split('LR1',s)}}
DEC LR1 1 ;; {{cy('LR1')}} INC LR1 1 ;; {{cy('LR1','LR2')}}
{{imm('LR1',2)}}
{% for p in range(2) %}
{{ld('LR1')}} {{vv('ADD.FIRST' if p == 0 else 'ADD','LR0',s)}} {{vv('ADD','LR2',s)}} INC LR1 1 ;;
{% endfor %}
INC LR1 4 ;; {{split('LR1',s)}}
{{imm('LR1',3)}} {{ld('LR1',cr.controls)}} {{v('ADD.FIRST',q,s)}}
{{imm('LR1',5)}} {{cy('LR1','LR0',cr.controls)}} INC LR1 3 ;;
{% for p in range(2) %}{{ld('LR1')}} {{vv('ADD','LR0',s)}} INC LR1 1 ;;{% endfor %}
{{split('LR1',s)}} DEC LR1 1 ;; {{cy('LR1')}} INC LR1 1 ;; {{cy('LR1','LR2')}}
{{imm('LR1',4)}}
{% for p in range(2) %}
{{ld('LR1')}} {{vv('ADD.FIRST' if p == 0 else 'ADD','LR0',s)}} {{vv('ADD','LR2',s)}} INC LR1 1 ;;
{% endfor %}
DEC LR1 2 ;; {{split('LR1',s)}}
{% endmacro %}
{{imm('LR1',5)}} MULT.VE LR0 CR0 0 LR0 {{s}} {{q}} ; ACC.ADD.FIRST ;;
{{store('LR1',s)}}
{{imm('LR12',2)}}
newton:
{{refine()}}
DEC LR12 1 ;; BNE LR12 CR0 newton ;;
SET LR7 LR4 ; SET LR9 CR0 ; SET LR6 {{cr.no}} ;;
{% macro affine(ds) %}
{{cy('LR7')}} INC LR7 1 ;; {{cy('LR7','LR2')}} INC LR7 1 ;;
{% for p in range(3) %}
{{ld('LR9',cr.affine)}} {{vv('ADD.FIRST' if p == 0 else 'ADD')}} {{vv('ADD','LR2')}} INC LR9 1 ;;
{% endfor %}
{{imm('LR1',12)}} {{split('LR1',ds)}} DEC LR1 1 ;; {{cy('LR1')}} INC LR1 1 ;; {{cy('LR1','LR2')}}
{{imm('LR1',4)}}
{% for p in range(2) %}
{{ld('LR1')}}
MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{q}} ; ACC.{{'ADD.FIRST' if p == 0 else 'ADD'}} ;;
MULT.RC.VE LR2 LR0 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR1 1 ;;
{% endfor %}
{% for p in range(3) %}{{ld('LR9',cr.affine)}} {{v('ADD',q,ds)}} INC LR9 1 ;;{% endfor %}
{{store('LR14',ds,'identity',oq,cr.out0)}} INC LR14 1 ;;
{% endmacro %}
DEC LR6 1 ;; BEQ LR6 CR0 affine_tail ;;
affine_more:
{{affine(f)}} DEC LR6 1 ;; BNE LR6 CR0 affine_more ;;
affine_tail:
{{affine(t)}}
DEC LR15 1 ;; BNE LR15 CR0 sample ;;
HALT ;;
