{% set iq = cr.input_config ~ '.L' %}
{% set pq = cr.input_config ~ '.H' %}
{% set sq = cr.norm ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set q = cr.norm ~ '.L' %}
{% set scalar = cr.norm ~ '.H' %}
{% set full = cr.ds ~ '.L' %}
{% set tail = cr.ds ~ '.H' %}
{% macro imm(r,n) %}
SET {{r}} CR0 ;;
{% if n <= 127 %}
{% if n %}INC {{r}} {{n}} ;;{% endif %}
{% else %}
{% for bit in range(n.bit_length()-1,-1,-1) %}
{% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
{% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
{% macro lut(base) %}
SET LR1 CR0 ;;
{% for i in range(5) %}LD.LUT {{i}} {{base}} LR1 {% if not loop.first %}; INC LR1 1{% endif %} ;;{% endfor %}
{% endmacro %}
{% macro tap(src,first=false,advance='',branch='') %}
{% for p in range(2) %}
MULT.RC.VE LR0 {{src}} 0 LR0 {{full}} {{iq}} ; ACC.ADD{{'.FIRST' if first and loop.first else ''}} ; LD.MULT.CYCLIC LR11 {{cr.w}} LR0 ; INC LR11 1 {% if loop.first %}{{advance}}{% elif loop.last %}{{branch}}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro ld(ptr,base=cr.tmp) %}LD.MULT R0 {{ptr}} {{base}} ;;{% endmacro %}
{% macro cy(ptr,slot='LR0',base=cr.tmp) %}LD.MULT.CYCLIC {{ptr}} {{base}} {{slot}} ;;{% endmacro %}
{% macro ve(op,fmt=q,ds=full) %}MULT.VE LR0 CR1 0 LR0 {{ds}} {{fmt}} ; ACC.{{op}} ;;{% endmacro %}
{% macro vv(slot,op,ds=full) %}MULT.RC.VV {{slot}} R0 0 LR0 {{ds}} {{q}} ; ACC.{{op}} ;;{% endmacro %}
{% macro store(ptr,ds=full,fmt=q,act='identity') %}ACTIVATE.QUANTIZE {{act}} {{ds}} {{fmt}} {{cr.tmp}} {{ptr}} ;;{% endmacro %}
{% macro split(ptr,ds=full) %}
{{store(ptr,ds)}} {{ld(ptr)}} {{ve('SUB',q,ds)}}
INC {{ptr}} 1 ;; {{store(ptr,ds)}} INC {{ptr}} 1 ;;
{% endmacro %}
{% macro finish_gelu(ds) %}
{# GELU(x) = relu(x) + GELU(-abs(x)). Sample only the small correction. #}
{{imm('LR3',10)}} {{split('LR3',ds)}}
{{imm('LR3',10)}} {{ld('LR3')}} {{ve('ADD.FIRST')}} INC LR3 1 ;;
{{ld('LR3')}} {{ve('ADD')}}
MULT.VE LR0 CR0 0 LR0 {{full}} {{q}} ; ACC.MAX ;;
{{imm('LR3',12)}} {{split('LR3',ds)}}
{{imm('LR3',10)}}
{% for p in range(2) %}{{ld('LR3')}} {{ve('ADD.FIRST' if loop.first else 'ADD')}} INC LR3 1 ;;{% endfor %}
{% for p in range(2) %}{{ld('LR3')}} {{ve('SUB')}} {{ve('SUB')}} INC LR3 1 ;;{% endfor %}
{{ld('LR0',cr.scalars)}} {{ve('MAX')}}
SET LR3 CR0 ;;
{{imm('LR1',5)}} {{ld('LR1',cr.scalars)}} {{ve('ADD')}}
INC LR1 1 ;; {{ld('LR1',cr.scalars)}}
{% for p in range(8) %}
{{store('LR3',ds,pq,'generic')}}
{% if not loop.last %}MULT.VE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.ADD ; INC LR3 1 ;;{% endif %}
{% endfor %}
SET LR3 CR0 ;; {{ld('LR3')}}
{% for p in range(8) %}
MULT.VE LR0 {{cr.sample_scale}} 0 LR0 {{full}} {{pq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR3 1 ; LD.MULT R0 LR3 {{cr.tmp}}{% endif %} ;;
{% endfor %}
{{imm('LR3',12)}}
{% for p in range(2) %}{{ld('LR3')}} {{ve('ADD')}} INC LR3 1 ;;{% endfor %}
{{split('LR5',ds)}}
{% endmacro %}

SET LR0 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
SET LR2 CR0 ;; INC LR2 128 ;;
{{imm('LR15',s0_m)}}
row:
{{lut(cr.lut)}}
SET LR11 CR0 ; SET LR5 CR0 ; SET LR12 {{cr.tiles}} ;;
INC LR5 16 ;;
tile:
{{cy('LR11','LR0',cr.w)}} SET LR9 LR14 ;;
{{tap('CR1',true)}}
{% macro chunk(count,label,repeat=false) %}
{% if repeat %}{{imm('LR8',s0_k//128)}}{% endif %}
{{imm('LR7',count-1)}}
chunk_{{label}}:
LD.MULT R0 LR9 {{cr.in0}} ; SET LR6 CR0 ;;
DEC LR6 1 ; INC LR9 1 ;;
lane_{{label}}:
{{tap('LR6',false,'; INC LR6 1','; BLT.S LR6 LR7 lane_' ~ label)}}
{% if repeat %}DEC LR8 1 ;; BNE LR8 CR0 chunk_{{label}} ;;{% endif %}
{% endmacro %}
{% if s0_k >= 128 %}{{chunk(128,'full',true)}}{% endif %}
{% if s0_k % 128 %}{{chunk(s0_k%128,'tail')}}{% endif %}
{% if s0_n % 128 %}BEQ LR12 CR1 gelu_tail ;;{% endif %}
{{finish_gelu(full)}}
{% if s0_n % 128 %}
DEC LR12 1 ; B tile ;;
gelu_tail:
{{finish_gelu(tail)}}
{% else %}
DEC LR12 1 ;; BNE LR12 CR0 tile ;;
{% endif %}
SET LR14 LR9 ;;

{# Mean: reduce both digits of the GELU row, then scale the scalar sum. #}
SET LR5 CR0 ; SET LR12 {{cr.tiles}} ;;
INC LR5 16 ;;
{{ld('LR5')}}
{% for p in range(2*((s0_n+127)//128)) if 2*((s0_n+127)//128) <= 32 %}
MULT.VE LR0 CR1 0 LR0 {{full}} {{sq}} ; AGG.SUM{{'.FIRST' if loop.first else ''}} LR0 {{full}}{% if not loop.last %} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}}{% endif %} ;;
{% endfor %}
{% if 2*((s0_n+127)//128) > 32 %}
{{imm('LR7',16+2*((s0_n+127)//128)-2)}}
MULT.VE LR0 CR1 0 LR0 {{full}} {{sq}} ; AGG.SUM.FIRST LR0 {{full}} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ;;
sum_more:
MULT.VE LR0 CR1 0 LR0 {{full}} {{sq}} ; AGG.SUM LR0 {{full}} ; INC LR5 1 ; LD.MULT R0 LR5 {{cr.tmp}} ; BLT.S LR5 LR7 sum_more ;;
MULT.VE LR0 CR1 0 LR0 {{full}} {{sq}} ; AGG.SUM LR0 {{full}} ;;
{% endif %}
{{imm('LR1',4)}} {{split('LR1',scalar)}}
{{imm('LR1',4)}} {{cy('LR1')}} INC LR1 1 ;; {{cy('LR1','LR2')}}
SET LR1 CR1 ;;
{% for p in range(2) %}
{{ld('LR1',cr.scalars)}} {{vv('LR0','ADD.FIRST' if loop.first else 'ADD',scalar)}} {{vv('LR2','ADD',scalar)}} INC LR1 1 ;;
{% endfor %}
{{imm('LR1',4)}} {{split('LR1',scalar)}}

{# Center each chunk and preserve the rounding residual for variance and affine. #}
SET LR5 CR0 ; SET LR12 {{cr.tiles}} ;;
INC LR5 16 ;;
{{imm('LR3',16+2*((s0_n+127)//128))}}
center:
{{ld('LR5')}} {{ve('ADD.FIRST',sq)}}
INC LR5 1 ;; {{ld('LR5')}} {{ve('ADD',sq)}}
{{imm('LR1',4)}}
{% for p in range(2) %}
{{ld('LR1')}} MULT.EE LR0 CR1 0 LR0 {{full}} {{q}} ; ACC.SUB ; INC LR1 1 ;;
{% endfor %}
{% if s0_n % 128 %}BEQ LR12 CR1 center_tail ;;{% endif %}
{{split('LR3')}}
{% if s0_n % 128 %}
INC LR5 1 ; DEC LR12 1 ; B center ;;
center_tail:
{{split('LR3',tail)}}
{% else %}
INC LR5 1 ; DEC LR12 1 ;; BNE LR12 CR0 center ;;
{% endif %}

MULT.VE LR0 CR0 0 LR0 {{full}} {{q}} ; ACC.ADD.FIRST ; SET LR12 {{cr.tiles}} ;;
{{imm('LR3',16+2*((s0_n+127)//128))}}
variance:
{{cy('LR3')}}
MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ; INC LR3 1 ;;
{{ld('LR3')}}
{% for p in range(2) %}MULT.RC.VV LR0 R0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ;;{% endfor %}
{{cy('LR3')}}
MULT.RC.VS LR0 0 LR0 {{full}} {{q}} ; AGG.SUM LR0 {{full}} ; INC LR3 1 ; DEC LR12 1 ;;
BNE LR12 CR0 variance ;;
{{imm('LR1',3)}} {{ld('LR1',cr.scalars)}} {{ve('ADD',q,scalar)}}
{{lut(cr.lut_rsqrt)}}
{{imm('LR1',6)}} {{store('LR1',scalar,q,'rsqrt')}}
{{imm('LR1',4)}} {{split('LR1',scalar)}}

{# Newton correction: compute twice the refined inverse; gamma includes the half. #}
{{cy('LR1')}}
MULT.RC.VS LR0 0 LR0 {{scalar}} {{q}} ; ACC.ADD.FIRST ; INC LR1 1 ;;
{{split('LR1',scalar)}}
DEC LR1 2 ;; {{cy('LR1')}} INC LR1 1 ;; {{cy('LR1','LR2')}}
{{imm('LR1',4)}} {{ld('LR1',cr.scalars)}} {{ve('ADD.FIRST',q,scalar)}}
{% for p in range(2) %}
{{imm('LR1',4+p)}} {{ld('LR1')}}
{% for slot in ['LR0','LR2'] %}
{{vv(slot,'SUB',scalar)}}
{% endfor %}
{% endfor %}
{{imm('LR1',9)}} {{split('LR1',scalar)}}
{{imm('LR1',6)}} {{cy('LR1')}}
{{imm('LR1',9)}}
{% for p in range(2) %}
{{ld('LR1')}} {{vv('LR0','ADD.FIRST' if loop.first else 'ADD',scalar)}} INC LR1 1 ;;
{% endfor %}
{{imm('LR1',6)}} {{split('LR1',scalar)}}

SET LR4 CR0 ; SET LR12 {{cr.tiles}} ;;
{{imm('LR3',16+2*((s0_n+127)//128))}}
affine:
{{cy('LR3')}} INC LR3 1 ;; {{cy('LR3','LR2')}} INC LR3 1 ;;
{% for p in range(2) %}
{{ld('LR4',cr.affine)}} {{vv('LR0','ADD.FIRST' if loop.first else 'ADD')}} {{vv('LR2','ADD')}} INC LR4 1 ;;
{% endfor %}
{{imm('LR1',9)}} {{split('LR1')}}
{{imm('LR1',9)}} {{cy('LR1')}} INC LR1 1 ;; {{cy('LR1','LR2')}}
{{imm('LR1',6)}}
{% for p in range(2) %}
{{ld('LR1')}}
{% for slot in ['LR0','LR2'] %}
MULT.RC.VE {{slot}} LR0 0 LR0 {{full}} {{q}} ; ACC.{{'ADD.FIRST' if p == 0 and loop.first else 'ADD'}} ;;
{% endfor %}
INC LR1 1 ;;
{% endfor %}
{% for p in range(2) %}{{ld('LR4',cr.affine)}} {{ve('ADD')}} INC LR4 1 ;;{% endfor %}
{% macro emit(ds) %}ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{oq}} {{cr.out0}} LR13 ;; INC LR13 1 ;;{% endmacro %}
{% if s0_n % 128 %}BEQ LR12 CR1 out_tail ;;{% endif %}
{{emit(full)}}
{% if s0_n % 128 %}
DEC LR12 1 ; B affine ;;
out_tail:
{{emit(tail)}}
{% else %}
DEC LR12 1 ;; BNE LR12 CR0 affine ;;
{% endif %}
DEC LR15 1 ;; BNE LR15 CR0 row ;;
HALT ;;
