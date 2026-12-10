{% set p = (s0_m + 127) // 128 %}
{% set b = s0_n // 128 %}
{% set f = cr.ds ~ '.L' %}
{% set one = cr.ds ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qp = cr.partial_format ~ '.L' %}
{% set ql = cr.partial_format ~ '.H' %}
{% set q = cr.qf_in1 ~ '.L' %}
{% set qc = cr.qf_coeff ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro at(r,n) %}
 SET {{r}} CR0 ;;
 {% for _ in range(n // 255) %}INC {{r}} 255 ;;{% endfor %}
 {% if n % 255 %}INC {{r}} {{n % 255}} ;;{% endif %}
{% endmacro %}
{% macro ve(z,op='ADD',fmt=q) %}
 MULT.VE {{z}} CR1 0 {{z}} {{f}} {{fmt}} ; ACC.{{op}}
{% endmacro %}
{% macro save(base,reg,fmt=q,ds=f,act='identity') %}
 ACTIVATE.QUANTIZE {{act}} {{ds}} {{fmt}} {{base}} {{reg}}
{% endmacro %}

 SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 {{at('LR14',2)}}
 {{at('LR7',s0_n*p)}}
 {{at('LR13',2*s0_n*p)}}
 {{at('LR12',p)}}
m_tile:
 SET LR3 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
 {{at('LR8',b)}}
column:
 SET LR2 LR5 ; SET LR1 CR0 ;;
 SET LR10 LR3 ;;
 INC LR10 {{s0_k//128}} ;;
 LD.MULT R0 LR3 {{cr.w}} ;;
 LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{f}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 {{p}} ; INC LR3 1 ;;
 B group_mac ;;
group:
 SET LR1 CR0 ; LD.MULT R0 LR3 {{cr.w}} ;;
 LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 {{p}} ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{f}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 {{p}} ; INC LR3 1 ;;
group_mac:
 {{at('LR11',125)}}
mac:
 MULT.RC.VE LR0 LR1 0 LR0 {{f}} {{qi}} ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; INC LR2 {{p}} ; INC LR1 1 ; BLT.S LR1 LR11 mac ;;
 MULT.RC.VE LR0 LR1 0 LR0 {{f}} {{qi}} ; ACC.ADD ; INC LR1 1 ;;
 {% if s0_k // 128 > 1 %}
 BLT.S LR3 LR10 group ;;
 {% endif %}
 BEQ LR15 CR0 bias ;;
 BEQ LR15 LR14 checkpoint ;;
 LD.MULT R0 LR6 {{cr.partial}} ;;
 {{ve('LR0','ADD',qp)}} ; LD.MULT R0 LR7 {{cr.partial}} ;;
 {{ve('LR0','ADD',ql)}} ; LD.MULT R0 LR13 {{cr.partial}} ;;
 {{ve('LR0','ADD',ql)}} ; BGE.S LR15 LR14 checkpoint ;;
bias:
 {% if s0_bias %}
 LD.MULT R0 LR9 {{cr.coeff}} ; SET LR11 LR9 ;;
 INC LR11 {{b}} ;;
 MULT.EE LR4 CR1 0 LR0 {{f}} {{qc}} ; ACC.ADD ; LD.MULT R0 LR11 {{cr.coeff}} ;;
 MULT.EE LR4 CR1 0 LR0 {{f}} {{qc}} ; ACC.ADD ;;
 {% endif %}
checkpoint:
 {{save(cr.partial,'LR6',qp)}} ;;
 LD.MULT R0 LR6 {{cr.partial}} ;;
 {{ve('LR0','SUB',qp)}} ; {{save(cr.partial,'LR7',ql)}} ; INC LR6 1 ; INC.MODP2 LR4 CR1 7 ;;
 LD.MULT R0 LR7 {{cr.partial}} ;;
 {{ve('LR0','SUB',ql)}} ; {{save(cr.partial,'LR13',ql)}} ; INC LR7 1 ;;
 INC LR13 1 ;;
 BNE LR4 CR0 next_column ;;
 INC LR9 1 ;;
next_column:
 BLT.S LR9 LR8 column ;;
 INC LR5 1 ;;
 BLT.S LR5 LR12 m_tile ;;
 BGE.S LR15 LR14 finish ;;

 SET LR13 CR0 ; SET LR6 CR0 ; SET LR5 CR0 ;;
 SET LR4 CR0 ;;
 {% for i in range(5) %}LD.LUT {{i}} {{cr.lut_rsqrt}} LR13{% if not loop.first %} ; INC LR13 1{% endif %} ;;{% endfor %}
 SET LR13 CR0 ;;
 {{at('LR12',128)}}
 {{at('LR14',256)}}
 {{at('LR7',s0_m*b)}}
row:
 SET LR8 LR5 ; SET LR10 CR0 ; SET LR11 LR6 ;;
 {{at('LR9',b)}}
 {% macro gather(label,fmt) %}
 SET LR0 CR0 ; SET LR1 CR0 ;;
 SET LR2 CR0 ; SET LR3 CR0 ; ADDB LRD0 LR4 ;;
 {{at('LR0',126)}}
 LD.MULT R0 LR8 {{cr.partial}} ;;
 {{ve('LR13','ADD',fmt) | replace('ACC.ADD','ACC.RESHAPE LRD0 LRD2 7')}} ; INC LR8 1 ; LD.MULT R0 LR8 {{cr.partial}} ;;
{{label}}:
 {{ve('LR13','ADD',fmt) | replace('ACC.ADD','ACC.RESHAPE LRD0 LRD2 7')}} ; INC LR8 1 ; ADDBI LRD2 1 ; LD.MULT R0 LR8 {{cr.partial}} ; DEC LR0 1 ; BNE LR0 CR1 {{label}} ;;
 {{ve('LR13','ADD',fmt) | replace('ACC.ADD','ACC.RESHAPE LRD0 LRD2 7')}} ; INC LR8 1 ; ADDBI LRD2 1 ;;
 {% endmacro %}
gather_block:
 {{gather('gather_hi',qp)}}
 {{at('LR1',2*b)}}
 {{save(cr.tmp,'LR1')}} ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{ve('LR13','SUB')}} ; INC LR1 1 ; {{save(cr.tmp,'LR1')}} ;;
 {% for _ in range((s0_n*p-128)//255) %}INC LR8 255 ;;{% endfor %}
 {% if (s0_n*p-128)%255 %}INC LR8 {{(s0_n*p-128)%255}} ;;{% endif %}
 {{gather('gather_lo',ql)}}
 {{at('LR1',2*b+2)}}
 {{save(cr.tmp,'LR1',qp)}} ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{ve('LR13','SUB',qp)}} ; INC LR1 1 ; {{save(cr.tmp,'LR1',qp)}} ;;
 {% for _ in range((s0_n*p-128)//255) %}INC LR8 255 ;;{% endfor %}
 {% if (s0_n*p-128)%255 %}INC LR8 {{(s0_n*p-128)%255}} ;;{% endif %}
 {{gather('gather_tail',ql)}}
 {{at('LR1',2*b+2)}}
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{ve('LR13','ADD',qp)}} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{ve('LR13','ADD',qp)}} ;;
 {{at('LR1',2*b)}}
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{ve('LR13')}} ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.tmp}} ;;
 {{ve('LR13')}} ; LD.MULT R0 LR11 {{cr.in1}} ;;
 {{ve('LR13')}} ; {{save(cr.tmp,'LR10')}} ; INC LR11 1 ;;
 LD.MULT R0 LR10 {{cr.tmp}} ;;
 {{ve('LR13','SUB')}} ; INC LR10 1 ; {{save(cr.tmp,'LR10')}} ;;
 {% for _ in range(2*s0_n*p//255) %}DEC LR8 255 ;;{% endfor %}
 {% if 2*s0_n*p%255 %}DEC LR8 {{2*s0_n*p%255}} ;;{% endif %}
 INC LR10 1 ; DEC LR9 1 ; BNE LR9 CR1 gather_block ;;

 {% macro average() %}
 {{at('LR10',2*b)}}
 {{save(cr.tmp,'LR10',q,one)}} ;;
 LD.MULT R0 LR10 {{cr.tmp}} ;;
 {{ve('LR13','SUB')}} ; INC LR10 1 ; {{save(cr.tmp,'LR10',q,one)}} ;;
 LD.MULT R1 LR10 {{cr.tmp}} ;;
 DEC LR10 1 ;;
 {{at('LR11',7*b)}}
 LD.MULT.CYCLIC LR11 {{cr.coeff}} LR12 ;;
 MULT.RC.VE LR12 LR13 0 LR13 {{f}} {{qc}} ; ACC.ADD.FIRST ;;
 MULT.RC.VE LR12 LR12 0 LR13 {{f}} {{qc}} ; ACC.ADD ; LD.MULT.CYCLIC LR11 {{cr.coeff}} LR12 ; INC LR11 1 ;;
 MULT.RC.VE LR12 LR12 0 LR13 {{f}} {{qc}} ; ACC.ADD ;;
 MULT.RC.VE LR12 LR13 0 LR13 {{f}} {{qc}} ; ACC.ADD ; INC LR11 1 ;;
 {% endmacro %}
 {% macro pair(reg) %}
 {{save(cr.tmp,reg)}} ;;
 LD.MULT R0 {{reg}} {{cr.tmp}} ;;
 {{ve('LR13','SUB')}} ; INC {{reg}} 1 ; {{save(cr.tmp,reg)}} ;;
 {% endmacro %}
 SET LR10 CR0 ;
 {{at('LR9',2*b)}}
 LD.MULT R0 LR10 {{cr.tmp}} ;;
 MULT.VE LR13 CR1 0 LR13 {{f}} {{q}} ; AGG.SUM.FIRST LR13 {{f}} ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.tmp}} ;;
mean:
 MULT.VE LR13 CR1 0 LR13 {{f}} {{q}} ; AGG.SUM LR13 {{f}} ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.tmp}} ;;
 BLT.S LR10 LR9 mean ;;
 {{average()}}
 {{pair('LR10')}}
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR14 ;;
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR12 ; DEC LR10 1 ;;
 SET LR10 CR0 ;;
center:
 LD.MULT R0 LR10 {{cr.tmp}} ;;
 {{ve('LR13','ADD.FIRST')}} ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.tmp}} ;;
 {{ve('LR13')}} ; DEC LR10 1 ;;
 MULT.RC.VE LR12 CR1 0 LR13 {{f}} {{q}} ; ACC.SUB ;;
 MULT.RC.VE LR14 CR1 0 LR13 {{f}} {{q}} ; ACC.SUB ;;
 {{pair('LR10')}}
 INC LR10 1 ;;
 BLT.S LR10 LR9 center ;;
 SET LR10 CR0 ;;
 MULT.VE LR13 CR0 0 LR13 {{f}} {{q}} ; ACC.ADD.FIRST ;;
variance:
 LD.MULT.CYCLIC LR10 {{cr.tmp}} LR12 ;;
 MULT.RC.VS LR12 0 LR13 {{f}} {{q}} ; AGG.SUM LR13 {{f}} ; INC LR10 1 ; LD.MULT R1 LR10 {{cr.tmp}} ;;
 MULT.RC.VV LR12 R1 0 LR13 {{f}} {{q}} ; AGG.SUM LR13 {{f}} ;;
 MULT.RC.VV LR12 R1 0 LR13 {{f}} {{q}} ; AGG.SUM LR13 {{f}} ; LD.MULT.CYCLIC LR10 {{cr.tmp}} LR12 ;;
 MULT.RC.VS LR12 0 LR13 {{f}} {{q}} ; AGG.SUM LR13 {{f}} ; INC LR10 1 ;;
 BLT.S LR10 LR9 variance ;;
 {{average()}}
 LD.MULT R0 LR11 {{cr.coeff}} ;;
 {{ve('LR13','ADD',qc)}} ;;
 {{at('LR1',2*b+4)}}
 {{save(cr.tmp,'LR1',q,f,'rsqrt')}} ;;
 {% if true %}
 {{pair('LR10')}}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR12 ;;
 {{at('LR1',2*b+5)}}
 MULT.RC.VS LR12 0 LR13 {{f}} {{q}} ; ACC.ADD.FIRST ;;
 {{pair('LR1')}}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR14 ;;
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR13 ; DEC LR1 1 ;;
 LD.MULT R1 LR10 {{cr.tmp}} ;;
 LD.MULT R0 LR10 {{cr.tmp}} ; DEC LR10 1 ;;
 {% for pairslot in ['LR13','LR14'] %}
 {% for r in ['R0','R1'] %}
 MULT.RC.VV {{pairslot}} {{r}} 0 LR13 {{f}} {{q}} ; ACC.ADD{% if pairslot == 'LR13' and r == 'R0' %}.FIRST{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {{pair('LR1')}}
 LD.MULT R1 LR1 {{cr.tmp}} ;;
 LD.MULT R0 LR1 {{cr.tmp}} ; DEC LR1 1 ;;
 {{ve('LR13','SUB.FIRST')}} ; LD.MULT R0 LR11 {{cr.coeff}} ; INC LR11 1 ;;
 MULT.EE LR12 CR1 0 LR13 {{f}} {{q}} ; ACC.SUB ;;
 {{ve('LR13','ADD',qc)}} ; {{save(cr.tmp,'LR1')}} ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.RC.VV LR12 R0 0 LR13 {{f}} {{q}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR11 {{cr.coeff}} LR14 ; INC LR11 1 ;;
 {{save(cr.tmp,'LR1')}} ;;
 LD.MULT R0 LR1 {{cr.tmp}} ;;
 MULT.RC.VV LR14 R0 0 LR13 {{f}} {{q}} ; ACC.ADD.FIRST ; {{save(cr.tmp,'LR1')}} ;;
 {{at('LR2',384)}}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR2 ; SET LR11 LR6 ;;
 {% else %}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR12 ; SET LR11 LR6 ;;
 {% endif %}
 SET LR10 CR0 ;;
 {{at('LR8',2*b)}}
affine:
 LD.MULT R0 LR10 {{cr.tmp}} ;;
 MULT.RC.VV LR12 R0 0 LR13 {{f}} {{q}} ; ACC.ADD.FIRST ;;
 MULT.RC.VV LR2 R0 0 LR13 {{f}} {{q}} ; ACC.ADD ; INC LR10 1 ; LD.MULT R0 LR10 {{cr.tmp}} ;;
 MULT.RC.VV LR12 R0 0 LR13 {{f}} {{q}} ; ACC.ADD ;;
 MULT.RC.VV LR2 R0 0 LR13 {{f}} {{q}} ; ACC.ADD ;;
 {{at('LR1',2*b+2)}}
 {{pair('LR1')}}
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR14 ;;
 LD.MULT.CYCLIC LR1 {{cr.tmp}} LR13 ; SET LR0 LR8 ; DEC LR1 1 ;;
 LD.MULT R0 LR8 {{cr.coeff}} ;;
 MULT.RC.VV LR13 R0 0 LR13 {{f}} {{qc}} ; ACC.ADD.FIRST ;;
 MULT.RC.VV LR14 R0 0 LR13 {{f}} {{qc}} ; ACC.ADD ; LD.MULT R0 LR0 {{cr.coeff}} ; INC LR0 {{b}} ;;
 MULT.RC.VV LR13 R0 0 LR13 {{f}} {{qc}} ; ACC.ADD ;;
 MULT.RC.VV LR14 R0 0 LR13 {{f}} {{qc}} ; ACC.ADD ; LD.MULT R0 LR0 {{cr.coeff}} ; INC LR0 {{b}} ;;
 {{ve('LR13','ADD',qc)}} ; LD.MULT R0 LR0 {{cr.coeff}} ; INC LR0 {{b}} ;;
 {{ve('LR13','ADD',qc)}} ; {{save(cr.out0,'LR11',qo,f,act_out0 | default('identity'))}} ; INC LR8 1 ; INC LR10 1 ;;
 INC LR11 1 ; BLT.S LR10 LR9 affine ;;
 SET LR6 LR11 ; INC.MODP2 LR4 CR1 7 ;;
 BNE LR4 CR0 row_next ;;
 {% for _ in range(s0_n//255) %}INC LR5 255 ;;{% endfor %}
 {% if s0_n%255 %}INC LR5 {{s0_n%255}} ;;{% endif %}
row_next:
 BLT.S LR6 LR7 row ;;
finish:
 HALT ;;
