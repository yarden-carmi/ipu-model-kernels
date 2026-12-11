{% set t = s0_n // 128 %}
{% set d = cr.full ~ '.L' %}
{% set q = cr.qf_out0 ~ '.L' %}
{% set c = cr.qf_coeff ~ '.L' %}
{% macro lane_hi() %}
 MULT.RC.VE LR0 LR5 0 LR0 {{d}} {{cr.qf_in0}}.L ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% endmacro %}
{% macro mulpieces(a, na, b, nb) %}
 {% for i in range(na) %}
 {{num('LR10',2*t+a+i)}}
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ;;
 {{num('LR11',2*t+b)}}
 LD.MULT R0 LR11 {{cr.tmp}} ;;
 {% for j in range(nb) %}
 MULT.RC.VV LR0 R0 0 LR0 {{d}} {{q}} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if not loop.last %} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
 {% endfor %}
{% endmacro %}
{% macro newton(n) %}
 {{mulpieces(2,n,2,n)}}
 {{num('LR10',4+2*t)}}
 {{pair(cr.tmp,'LR10')}}
 {{mulpieces(0,2,4,2)}}
 {{num('LR10',6+2*t)}}
 {{pair(cr.tmp,'LR10')}}
 {{mulpieces(2,n,6,2)}}
 {{num('LR10',8+2*t)}}
 {{pair(cr.tmp,'LR10')}}
 {{num('LR11',6*t+3)}}
 LD.MULT R1 LR11 {{cr.coeff}} ;;
 {% for i in range(n) %}
 {{num('LR10',2*t+2+i)}}
 LD.MULT R0 LR10 {{cr.tmp}} ;;
 {{vec('ADD.FIRST' if loop.first else 'ADD')}} ;;
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{d}} {{q}} ; ACC.ADD ;;
 {% endfor %}
 {% for i in range(2) %}
 {{num('LR10',2*t+8+i)}}
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{d}} {{q}} ; ACC.SUB ;;
 {% endfor %}
 {{num('LR10',2*t+2)}}
 {{pair(cr.tmp,'LR10')}}
{% endmacro %}
{% macro lane_lo(more) %}
 MULT.RC.VE LR0 LR5 0 LR0 {{d}} {{cr.qf_in0}}.L ; ACC.ADD ; {% if more %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; BLT.S LR5 LR14 lane{% else %}DEC LR9 1 ; BNE LR9 CR1 chunk{% endif %} ;;
{% endmacro %}
{% macro num(r, v) %}
 SET {{r}} CR0 ;;
 {% for i in range(v // 255) %}INC {{r}} 255 ;;{% endfor %}
 {% if v % 255 %}INC {{r}} {{v % 255}} ;;{% endif %}
{% endmacro %}
{% macro vec(op='ADD', fmt=q, src='LR0', scalar='CR1') %}
 MULT.VE {{src}} {{scalar}} 0 LR0 {{d}} {{fmt}} ; ACC.{{op}}
{%- endmacro %}
{% macro save(base, ptr, act='identity') %}
 ACTIVATE.QUANTIZE {{act}} {{d}} {{q}} {{base}} {{ptr}}
{%- endmacro %}
{% macro pair(base, ptr) %}
 {{save(base, ptr)}} ;;
 LD.MULT R0 {{ptr}} {{base}} ;;
 INC {{ptr}} 1 ;;
 {{vec('SUB')}} ; {{save(base, ptr)}} ;;
{% endmacro %}
{% macro readpair(base, ptr, op='ADD') %}
 LD.MULT R0 {{ptr}} {{base}} ;;
 {{vec(op)}} ; INC {{ptr}} 1 ; LD.MULT R0 {{ptr}} {{base}} ;;
 {{vec()}} ;;
{% endmacro %}
{% macro avg() %}
 {{num('LR10', 2*t)}}
 {{pair(cr.tmp,'LR10')}}
 {{num('LR11', 6*t)}}
 {% for i in range(2) %}
 LD.MULT.CYCLIC LR11 {{cr.coeff}} LR0 ; SET LR10 CR0 ;;
 INC LR10 {{2*t}} ; LD.MULT R0 LR10 {{cr.tmp}} ;;
 {% for j in range(2) %}
 MULT.RC.VE LR0 LR0 0 LR0 {{d}} {{q}} ; ACC.ADD{% if i == 0 and j == 0 %}.FIRST{% endif %}{% if j == 0 %} ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.tmp}}{% endif %} ;;
 {% endfor %}
 INC LR11 1 ;;
 {% endfor %}
{% endmacro %}
 SET LR0 CR0 ;;
{% for i in range(5) %}
 {% if i %}INC LR0 1 ;{% endif %} LD.LUT {{i}} {{cr.lut_rsqrt}} LR0 ;;
{% endfor %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
 {{num('LR1',128)}}
 {{num('LR13', s0_m)}}
 {{num('LR14', 126)}}
row:
 SET LR4 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
 DEC LR4 1 ; INC LR8 {{t}} ;;
tile:
 SET LR3 LR2 ; LD.MULT R0 LR2 {{cr.in0}} ;;
 {{vec('ADD.FIRST',fmt=cr.qf_in0 ~ '.L',scalar='CR0')}} ; DEC LR3 1 ;;
 {{num('LR9', s0_k // 128)}}
chunk:
 LD.MULT R0 LR3 {{cr.in0}} ; INC LR3 1 ; SET LR5 CR0 ;;
 LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; DEC LR5 1 ;;
lane:
 {{lane_hi()}}
 {{lane_lo(true)}}
 {{lane_hi()}}
 {{lane_lo(false)}}
 ADD LR10 LR6 LR6 ; SET LR11 CR1 ;;
 INC LR11 1 ;;
 BEQ LR15 CR0 finish_gemm ;;
 BEQ LR15 LR11 save_partial ;;
 {{readpair(cr.acc, 'LR10')}}
 DEC LR10 1 ;;
 BLT.S LR15 LR11 finish_gemm ;;
save_partial:
 {{pair(cr.acc,'LR10')}}
 B next_tile ;;
finish_gemm:
 ADD LR10 LR7 LR7 ;;
 LD.MULT R0 LR10 {{cr.coeff}} ;;
 {{vec(fmt=c)}} ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.coeff}} ;;
 {{vec(fmt=c)}} ; LD.MULT R0 LR6 {{cr.in1}} ;;
 {{vec(fmt=cr.qf_in1 ~ '.L')}} ; DEC LR10 1 ;;
 {{pair(cr.tmp,'LR10')}}
next_tile:
 INC LR6 1 ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR1 tile ;;
 BLT.S LR15 LR11 normalize ;;
 B next_row ;;
normalize:
 {{vec('ADD.FIRST',scalar='CR0')}} ; SET LR9 CR0 ;;
 {{num('LR8', 2*t)}}
sum:
 LD.MULT R0 LR9 {{cr.tmp}} ;;
 MULT.VE LR0 CR1 0 LR0 {{d}} {{q}} ; AGG.SUM LR0 {{d}} ; INC LR9 1 ;;
 BLT.S LR9 LR8 sum ;;
 {{avg()}}
 {{num('LR10',2*t)}}
 {{pair(cr.tmp,'LR10')}}
 SET LR9 CR0 ;;
center:
 SET LR10 LR9 ;;
 {{readpair(cr.tmp,'LR10','ADD.FIRST')}}
 {{num('LR11',2*t)}}
 LD.MULT R0 LR11 {{cr.tmp}} ;;
 {{vec('SUB')}} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.tmp}} ;;
 {{vec('SUB')}} ; SET LR10 LR9 ;;
 {{pair(cr.tmp,'LR10')}}
 INC LR9 2 ;;
 BLT.S LR9 LR8 center ;;
 {{vec('ADD.FIRST',scalar='CR0')}} ; SET LR9 CR0 ;;
variance:
 LD.MULT.CYCLIC LR9 {{cr.tmp}} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{d}} {{q}} ; AGG.SUM LR0 {{d}} ; INC LR9 1 ; LD.MULT R0 LR9 {{cr.tmp}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{d}} {{q}} ; AGG.SUM LR0 {{d}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{d}} {{q}} ; AGG.SUM LR0 {{d}} ; LD.MULT.CYCLIC LR9 {{cr.tmp}} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{d}} {{q}} ; AGG.SUM LR0 {{d}} ; INC LR9 1 ;;
 BLT.S LR9 LR8 variance ;;
 {{avg()}}
 {{num('LR11',6*t+2)}}
 LD.MULT R0 LR11 {{cr.coeff}} ;;
 {{num('LR10',2*t+2)}}
 {{vec(fmt=c)}} ; {{save(cr.tmp,'LR10','rsqrt')}} ;;
 SET LR10 LR8 ;;
 {{pair(cr.tmp,'LR10')}}
 {{newton(1)}}
 {{newton(2)}}
 {{num('LR10',2*t+2)}}
 LD.MULT R1 LR10 {{cr.tmp}} ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR1 ; SET LR9 CR0 ;;
 DEC LR6 {{t}} ;;
affine:
 LD.MULT.CYCLIC LR9 {{cr.tmp}} LR0 ; ADD LR11 LR9 LR8 ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{d}} {{q}} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{cr.tmp}} ;;
 MULT.RC.VV LR1 R0 0 LR0 {{d}} {{q}} ; ACC.ADD ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.tmp}} LR0 ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{d}} {{q}} ; ACC.ADD ; LD.MULT R0 LR9 {{cr.tmp}} ;;
 MULT.RC.VV LR1 R0 0 LR0 {{d}} {{q}} ; ACC.ADD ; SET LR10 LR8 ;;
 INC LR10 10 ;;
 {{pair(cr.tmp,'LR10')}}
 DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR0 ;;
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR1 ; INC LR10 1 ;;
 LD.MULT R0 LR11 {{cr.coeff}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{d}} {{q}} ; ACC.ADD.FIRST ;;
 MULT.RC.VV LR1 R0 0 LR0 {{d}} {{q}} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.coeff}} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{d}} {{q}} ; ACC.ADD ;;
 MULT.RC.VV LR1 R0 0 LR0 {{d}} {{q}} ; ACC.ADD ; ADD LR11 LR11 LR8 ;;
 DEC LR11 1 ; LD.MULT R0 LR11 {{cr.coeff}} ;;
 {{vec(fmt=c)}} ; INC LR11 1 ; LD.MULT R0 LR11 {{cr.coeff}} ;;
 {{vec(fmt=c)}} ; {{save(cr.out0,'LR6',act_out0 | default('identity'))}} ;;
 INC LR6 1 ; INC LR9 1 ;;
 BEQ LR9 LR8 next_row ;;
 {{num('LR10',2*t+2)}}
 LD.MULT R1 LR10 {{cr.tmp}} ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR1 ; B affine ;;
next_row:
 INC LR2 {{s0_k // 128}} ; DEC LR13 1 ; BNE LR13 CR1 row ;;
 HALT ;;
