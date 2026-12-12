{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set q = cr.qf_gamma ~ '.L' %}
{% set f = cr.des ~ '.L' %}
{% set s = cr.des ~ '.H' %}
{% macro imm(r,n) %}
 SET {{r}} CR0 ;;
 {% for b in range(n.bit_length()-1,-1,-1) %}
 {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
 {% if (n // 2**b) % 2 %}INC {{r}} 1 ;;{% endif %}
 {% endfor %}
{% endmacro %}
{% macro lut(base) %}
 SET LR7 CR0 ; LD.LUT 0 {{base}} LR7 ;;
 {% for i in range(1,5) %}INC LR7 1 ; LD.LUT {{i}} {{base}} LR7 ;;{% endfor %}
{% endmacro %}
{% macro ld(ptr,base=cr.tmp) %}LD.MULT R0 {{ptr}} {{base}} ;;{% endmacro %}
{% macro cy(ptr,slot='LR0',base=cr.tmp) %}LD.MULT.CYCLIC {{ptr}} {{base}} {{slot}} ;;{% endmacro %}
{% macro vec(op,fmt=q,ds=f) %}MULT.VE LR0 CR1 0 LR0 {{ds}} {{fmt}} ; ACC.{{op}} ;;{% endmacro %}
{% macro vv(op,slot='LR0',ds=f) %}MULT.RC.VV {{slot}} R0 0 LR0 {{ds}} {{q}} ; ACC.{{op}} ;;{% endmacro %}
{% macro store(ptr,ds=f,act='identity') %}ACTIVATE.QUANTIZE {{act}} {{ds}} {{q}} {{cr.tmp}} {{ptr}} ;;{% endmacro %}
{% macro digits(ptr,ds,count) %}
 {% for p in range(count) %}
 {{store(ptr,ds)}} {% if not loop.last %}{{ld(ptr)}} {{vec('SUB',q,ds)}}{% endif %}
 INC {{ptr}} 1 ;;
 {% endfor %}
{% endmacro %}
{% macro square(first) %}
 {{cy('LR6')}}
 MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{f}} ;;
 INC LR6 1 ;; {{ld('LR6')}}
 {% for p in range(2) %}MULT.RC.VV LR0 R0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ;;{% endfor %}
 {{cy('LR6')}}
 MULT.RC.VS LR0 0 LR0 {{f}} {{q}} ; AGG.SUM LR0 {{f}} ;;
 INC LR6 1 ;;
{% endmacro %}

 SET LR0 CR0 ; SET LR4 CR0 ; SET LR14 CR0 ;; SET LR11 CR0 ;;
 INC LR11 126 ;;
 {{imm('LR10',s0_m)}}
row:
 {{lut(cr.lut)}}
 SET LR5 CR0 ; SET LR8 CR0 ;;
 INC LR8 48 ;;
 {{imm('LR9',s0_n//128)}}
gemm_tile:
 SET LR2 LR14 ;;
 {{imm('LR3',s0_k//128)}}
 LD.MULT R0 LR5 {{cr.w}} ;;
 MULT.VE LR0 CR1 0 LR0 {{f}} {{iq}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ;;
gemm_chunk:
 LD.MULT R0 LR2 {{cr.in0}} ; SET LR1 CR0 ;;
 DEC LR1 1 ;;
gemm_lane:
 MULT.RC.VE LR0 LR1 0 LR0 {{f}} {{iq}} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{cr.w}} LR0 ; INC LR5 1 ; INC LR1 1 ; BLT.S LR1 LR11 gemm_lane ;;
 INC LR2 1 ; DEC LR3 1 ;; BNE LR3 CR0 gemm_chunk ;;
 {# GELU(x) = relu(x) + GELU(-abs(x)); store only the small correction through the LUT. #}
 SET LR6 CR0 ;; {{digits('LR6',f,3)}}
 SET LR6 CR0 ;;
 {% for p in range(3) %}{{ld('LR6')}} {{vec('ADD.FIRST' if p == 0 else 'ADD')}} INC LR6 1 ;;{% endfor %}
 MULT.VE LR0 CR0 0 LR0 {{f}} {{q}} ; ACC.MAX ;;
 {{digits('LR6',f,3)}}
 SET LR6 CR0 ;;
 {% for p in range(3) %}{{ld('LR6')}} {{vec('ADD.FIRST' if p == 0 else 'ADD')}} INC LR6 1 ;;{% endfor %}
 SET LR7 CR0 ;; INC LR7 4 ;; {{ld('LR7',cr.guard)}}
 {% for p in range(3) %}
 {{cy('LR6')}} MULT.RC.VE LR0 LR0 0 LR0 {{f}} {{q}} ; ACC.ADD ; INC LR6 1 ;;
 {% endfor %}
 LD.MULT R0 LR0 {{cr.guard}} ;;
 MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.MAX ;;
 SET LR6 CR0 ; SET LR7 CR1 ;; INC LR6 16 ;;
 {{ld('LR7',cr.guard)}}
 MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{f}} {{q}} {{cr.tmp}} LR6 ;;
 INC LR7 1 ;; {{ld('LR7',cr.guard)}}
 {% for p in range(7) %}
 INC LR6 1 ; MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{f}} {{q}} {{cr.tmp}} LR6 ;;
 {% endfor %}
 INC LR7 1 ;; {{ld('LR7',cr.guard)}}
 DEC LR6 7 ;; {{cy('LR6')}}
 {% for p in range(8) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{f}} {{q}} ; ACC.{{'ADD.FIRST' if p == 0 else 'ADD'}} {% if not loop.last %}; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.tmp}} LR0{% endif %} ;;
 {% endfor %}
 SET LR6 CR0 ;; INC LR6 3 ;;
 {% for p in range(3) %}{{ld('LR6')}} {{vec('ADD')}} INC LR6 1 ;;{% endfor %}
 SET LR7 CR0 ;; INC LR7 5 ;; {{ld('LR7',cr.guard)}}
 MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{f}} {{oq}} {{cr.tmp}} LR8 ;;
 INC LR7 1 ; INC LR8 1 ;; {{ld('LR7',cr.guard)}}
 MULT.VE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{f}} {{oq}} {{cr.tmp}} LR8 ; DEC LR9 1 ;;
 INC LR8 1 ; BNE LR9 CR0 gemm_tile ;;
 SET LR14 LR2 ;;

 {{lut(cr.lut_rsqrt)}}
 SET LR5 CR0 ; SET LR2 CR0 ;; INC LR5 48 ; INC LR2 128 ;;
 {{imm('LR3',s0_n//64)}}
 {{ld('LR5')}}
 MULT.VE LR0 CR1 0 LR0 {{f}} {{oq}} ; AGG.SUM.FIRST LR0 {{f}} ;;
 INC LR5 1 ; DEC LR3 1 ;; BEQ LR3 CR0 mean_ready ;;
mean_more:
 {{ld('LR5')}}
 MULT.VE LR0 CR1 0 LR0 {{f}} {{oq}} ; AGG.SUM LR0 {{f}} ;;
 INC LR5 1 ; DEC LR3 1 ;; BNE LR3 CR0 mean_more ;;
mean_ready:
 SET LR7 CR0 ;; INC LR7 2 ;; {{digits('LR7',s,3)}}
 {{cy('LR0','LR0',cr.scalars)}} SET LR1 CR1 ;; {{cy('LR1','LR2',cr.scalars)}} DEC LR7 3 ;;
 {% for p in range(3) %}
 {{ld('LR7')}} {{vv('ADD.FIRST' if p == 0 else 'ADD','LR0',s)}} {{vv('ADD','LR2',s)}} INC LR7 1 ;;
 {% endfor %}
 SET LR7 CR0 ;; {{digits('LR7',s,3)}}
 SET LR5 CR0 ; SET LR6 CR0 ;; INC LR5 48 ;;
 INC LR6 {{48 + s0_n//64}} ;;
 {{imm('LR3',s0_n//128)}}
center:
 {{ld('LR5')}} {{vec('ADD.FIRST',oq)}} SET LR7 CR0 ; INC LR5 1 ;;
 {{ld('LR5')}} {{vec('ADD',oq)}}
 {% for p in range(3) %}
 {{ld('LR7')}} MULT.EE LR0 CR1 0 LR0 {{f}} {{q}} ; ACC.SUB ; INC LR7 1 ;;
 {% endfor %}
 {{digits('LR6',f,2)}} INC LR5 1 ; DEC LR3 1 ;; BNE LR3 CR0 center ;;

 SET LR6 CR0 ;; INC LR6 {{48 + s0_n//64}} ;;
 {{imm('LR3',s0_n//128)}}
 {{square(true)}} DEC LR3 1 ;; BEQ LR3 CR0 variance_ready ;;
square_more:
 {{square(false)}} DEC LR3 1 ;; BNE LR3 CR0 square_more ;;
variance_ready:
 SET LR7 CR0 ;; INC LR7 2 ;;
 {% for p in range(2) %}{{ld('LR7',cr.scalars)}} {{vec('ADD',q,s)}} INC LR7 1 ;;{% endfor %}
 {{store('LR7',s,'rsqrt')}} SET LR7 CR0 ;; INC LR7 2 ;; {{digits('LR7',s,2)}}
 {{cy('LR7')}} MULT.RC.VS LR0 0 LR0 {{s}} {{q}} ; ACC.ADD.FIRST ;;
 INC LR7 1 ;; {{digits('LR7',s,2)}} DEC LR7 2 ;; {{cy('LR7')}}
 INC LR7 1 ;; {{cy('LR7','LR2')}}
 SET LR7 CR0 ;; INC LR7 4 ;; {{ld('LR7',cr.scalars)}} {{vec('ADD.FIRST',q,s)}} DEC LR7 2 ;;
 {% for p in range(2) %}{{ld('LR7')}} {{vv('SUB','LR0',s)}} {{vv('SUB','LR2',s)}} INC LR7 1 ;;{% endfor %}
 INC LR7 3 ;; {{digits('LR7',s,2)}} DEC LR7 5 ;; {{cy('LR7')}} INC LR7 3 ;;
 {% for p in range(2) %}{{ld('LR7')}} {{vv('ADD.FIRST' if p == 0 else 'ADD','LR0',s)}} INC LR7 1 ;;{% endfor %}
 INC LR7 1 ;; {{digits('LR7',s,2)}}
 SET LR3 CR0 ;; INC LR3 2 ;;
refine:
 SET LR7 CR0 ;; INC LR7 10 ;; {{cy('LR7')}} INC LR7 1 ;; {{cy('LR7','LR2')}}
 SET LR7 CR0 ;; INC LR7 5 ;; {{ld('LR7',cr.scalars)}}
 {{vv('ADD.FIRST','LR0',s)}} {{vv('ADD','LR2',s)}} INC LR7 7 ;; {{digits('LR7',s,2)}}
 DEC LR7 2 ;; {{cy('LR7')}} MULT.RC.VS LR0 0 LR0 {{s}} {{q}} ; ACC.ADD.FIRST ;;
 INC LR7 1 ;; {{ld('LR7')}}
 {% for p in range(2) %}{{vv('ADD','LR0',s)}}{% endfor %}
 {{cy('LR7')}} MULT.RC.VS LR0 0 LR0 {{s}} {{q}} ; ACC.ADD ;;
 DEC LR7 8 ;; {{digits('LR7',s,2)}} DEC LR7 2 ;; {{cy('LR7')}}
 INC LR7 1 ;; {{cy('LR7','LR2')}} DEC LR7 2 ;; {{ld('LR7',cr.scalars)}} {{vec('ADD.FIRST',q,s)}} DEC LR7 2 ;;
 {% for p in range(2) %}{{ld('LR7')}} {{vv('SUB','LR0',s)}} {{vv('SUB','LR2',s)}} INC LR7 1 ;;{% endfor %}
 INC LR7 3 ;; {{digits('LR7',s,2)}} INC LR7 3 ;; {{cy('LR7')}}
 INC LR7 1 ;; {{cy('LR7','LR2')}} DEC LR7 6 ;;
 {% for p in range(2) %}{{ld('LR7')}} {{vv('ADD.FIRST' if p == 0 else 'ADD','LR0',s)}} {{vv('ADD','LR2',s)}} INC LR7 1 ;;{% endfor %}
 INC LR7 1 ;; {{digits('LR7',s,2)}}
 DEC LR3 1 ;; BNE LR3 CR0 refine ;;

 SET LR6 CR0 ; SET LR8 CR0 ;; INC LR6 {{48 + s0_n//64}} ;;
 {{imm('LR3',s0_n//128)}}
affine:
 {{cy('LR6')}} INC LR6 1 ;; {{cy('LR6','LR2')}} INC LR6 1 ;;
 {% for p in range(3) %}
 {{ld('LR8',cr.gamma)}} {{vv('ADD.FIRST' if p == 0 else 'ADD')}} {{vv('ADD','LR2')}} INC LR8 1 ;;
 {% endfor %}
 SET LR7 CR0 ;; INC LR7 12 ;; {{digits('LR7',f,2)}}
 DEC LR7 2 ;; {{cy('LR7')}} INC LR7 1 ;; {{cy('LR7','LR2')}} DEC LR7 3 ;;
 {% for p in range(2) %}
 {{ld('LR7')}}
 MULT.RC.VE LR0 LR0 0 LR0 {{f}} {{q}} ; ACC.{{'ADD.FIRST' if p == 0 else 'ADD'}} ;;
 MULT.RC.VE LR2 LR0 0 LR0 {{f}} {{q}} ; ACC.ADD ; INC LR7 1 ;;
 {% endfor %}
 DEC LR8 3 ;;
 {% for p in range(3) %}{{ld('LR8',cr.beta)}} {{vec('ADD')}} INC LR8 1 ;;{% endfor %}
 ACTIVATE.QUANTIZE identity {{f}} {{oq}} {{cr.out0}} LR4 ; DEC LR3 1 ;;
 INC LR4 1 ; BNE LR3 CR0 affine ;;
 DEC LR10 1 ;; BNE LR10 CR0 row ;;
 HALT ;;
