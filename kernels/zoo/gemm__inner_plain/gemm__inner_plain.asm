{% set q = cr.qf_in0 ~ '.L' %}
{% set f = cr.ds_pair ~ '.H' %}
{% set t = cr.ds_pair ~ '.L' %}
{% set one = cr.single ~ '.L' %}
{% set tmp = cr.tmp %}
{% macro ptr(r,n) %}
 SET {{ r }} CR0 ;;
 {% if n %}INC {{ r }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro ve(op,imm='CR1',fmt=q) %}MULT.VE LR0 {{ imm }} 0 LR0 {{ f }} {{ fmt }} ; ACC.{{ op }}{% endmacro %}
{% macro store(r,ds=f,act='identity') %}ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ q }} {{ tmp }} {{ r }}{% endmacro %}
{% macro encode(r,n,ds=f) %}
 {{ store(r,ds) }} ;;
 {% for _ in range(n-1) %}
 LD.MULT R0 {{ r }} {{ tmp }} ;;
 {{ ve('SUB') }} ; INC {{ r }} 1 ; {{ store(r,ds) }} ;;
 {% endfor %}
{% endmacro %}
{% macro dot(advance,branch='') %}
 {% for i in range(2) %}
 MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if not loop.last or advance %} ; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0{% endif %} ; INC LR5 1{% if loop.first %} ; INC LR1 1{% else %}{{ branch }}{% endif %} ;;
 {% endfor %}
{% endmacro %}
{% macro chunk(width,label) %}
 LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR1 CR0 ; SET LR8 CR0 ;;
 DEC LR1 1 ; {% if width > 2 %}INC LR8 {{ width - 2 }} ; {% endif %}LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ;;
 {% if width > 1 %}
 dot_{{ label }}:
 {{ dot(true,' ; BLT.S LR1 LR8 dot_' ~ label) }}
 {% endif %}
 {{ dot(false) }}
 INC LR11 1 ;;
{% endmacro %}
{% macro average(dest) %}
 {{ ptr('LR1',0) }}
 {{ encode('LR1',3,one) }}
 SET LR6 {{ cr.tiles }} ;;
 ADD LR6 LR6 {{ cr.tiles }} ;;
 ADD LR6 LR6 {{ cr.tiles }} ;;
 ADD LR3 LR6 LR6 ;;
 ADD LR3 LR3 LR6 ;;
 {% for i in range(3) %}
 LD.MULT.CYCLIC LR3 {{ cr.b }} LR0 ; SET LR1 CR0 ;;
 {% for j in range(3) %}
 LD.MULT R0 LR1 {{ tmp }} ;;
 MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i==0 and j==0 %}.FIRST{% endif %} ; INC LR1 1 {% if loop.last %}; INC LR3 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {{ ptr('LR1',dest) }}
{% endmacro %}
{% macro product(a,na,b,nb,dest) %}
 {{ ptr('LR1',a) }}
 {{ ptr('LR3',b) }}
 {% for i in range(na) %}
 LD.MULT.CYCLIC LR1 {{ tmp }} LR0 ;;
 {% if i %}{{ ptr('LR3',b) }}{% endif %}
 {% for j in range(nb) %}
 {% if loop.first %}LD.MULT R0 LR3 {{ tmp }} ;;{% endif %}
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i==0 and j==0 %}.FIRST{% endif %}{% if not loop.last %} ; INC LR3 1 ; LD.MULT R0 LR3 {{ tmp }}{% else %} ; INC LR1 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {{ ptr('LR1',dest) }}
 {{ encode('LR1',3) }}
{% endmacro %}
{% macro newton(n) %}
 {{ product(12,n,12,n,15) }}
 {{ product(9,3,15,3,18) }}
 {{ product(12,n,18,3,21) }}
 {{ ptr('LR1',12) }}
 {% for i in range(n) %}
 LD.MULT R0 LR1 {{ tmp }} ;;
 {{ ve('ADD.FIRST' if loop.first else 'ADD') }} ; INC LR1 1 ;;
 {{ ve('ADD',cr.half) }} ;;
 {% endfor %}
 {{ ptr('LR1',21) }}
 {% for i in range(3) %}
 LD.MULT R0 LR1 {{ tmp }} ;;
 {{ ve('SUB',cr.half) }} ; INC LR1 1 ;;
 {% endfor %}
 {{ ptr('LR1',12) }}
 {{ encode('LR1',3) }}
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
 SET LR9 {{ cr.rows }} ; SET LR14 CR0 ;;
 DEC LR14 1 ;;
 {% for i in range(5) %}
 LD.LUT {{ i }} CR0 LR15 {% if i %}; INC LR15 1{% endif %} ;;
 {% endfor %}
row:
 SET LR7 CR0 ; SET LR5 CR0 ; SET LR15 {{ cr.tiles }} ;;
 {{ ptr('LR4',32) }}
tile:
 SET LR11 LR2 ; SET LR3 LR7 ;;
 {% for i in range(3) %}
 LD.MULT R0 LR3 {{ cr.b }} ;;
 {{ ve('ADD.FIRST' if loop.first else 'ADD') }} ; INC LR3 1 ;;
 {% endfor %}
 {% set chunks = s0_k // 128 %}
 {% if chunks %}
 {{ ptr('LR13',chunks) }}
k_chunk:
 {{ chunk(128,'full') }}
 DEC LR13 1 ;;
 BNE LR13 CR0 k_chunk ;;
 {% endif %}
 {% if s0_k % 128 %}{{ chunk(s0_k % 128,'partial') }}{% endif %}
 LD.MULT R0 LR10 {{ cr.in1 }} ;;
 {{ ve('ADD',fmt=cr.qf_in1 ~ '.L') }} ; INC LR10 1 ;;
 DEC LR15 1 ;;
 BEQ LR15 CR0 save_tail ;;
 {{ encode('LR4',3) }}
 INC LR4 1 ; INC LR7 3 ; B tile ;;
save_tail:
 {{ encode('LR4',3,t) }}

 {# Sum each stored piece; only lane zero of this accumulator is live. #}
 {{ ptr('LR4',32) }}
 SET LR15 {{ cr.tiles }} ; {{ ve('ADD.FIRST','CR0') }} ;;
sum_tile:
 {% for i in range(3) %}
 LD.MULT R0 LR4 {{ tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR4 1 ;;
 {% endfor %}
 DEC LR15 1 ;;
 BNE LR15 CR0 sum_tile ;;
 {{ average(4) }}
 {{ encode('LR1',3) }}

 {{ ptr('LR4',32) }}
 SET LR15 {{ cr.tiles }} ;;
center_tile:
 SET LR3 LR4 ;;
 {% for i in range(3) %}
 LD.MULT R0 LR3 {{ tmp }} ;;
 {{ ve('ADD.FIRST' if loop.first else 'ADD') }} ; INC LR3 1 ;;
 {% endfor %}
 {{ ptr('LR1',4) }}
 {% for i in range(3) %}
 LD.MULT R0 LR1 {{ tmp }} ;;
 {{ ve('SUB') }} ; INC LR1 1 ;;
 {% endfor %}
 DEC LR15 1 ;;
 BEQ LR15 CR0 center_tail ;;
 {{ encode('LR4',3) }}
 INC LR4 1 ; B center_tile ;;
center_tail:
 {{ encode('LR4',3,t) }}

 {{ ptr('LR4',32) }}
 SET LR15 {{ cr.tiles }} ; {{ ve('ADD.FIRST','CR0') }} ;;
variance_tile:
 SET LR3 LR4 ;;
 {% for i in range(3) %}
 LD.MULT.CYCLIC LR3 {{ tmp }} LR0 ; SET LR1 LR4 ;;
 {% for j in range(3) %}
 LD.MULT R0 LR1 {{ tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR1 1 {% if loop.last %}; INC LR3 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 INC LR4 3 ; DEC LR15 1 ;;
 BNE LR15 CR0 variance_tile ;;
 {{ average(9) }}
 LD.MULT R0 LR3 {{ cr.b }} ;;
 {{ ve('ADD') }} ;;
 {{ encode('LR1',3) }}
 {# Reload variance because the residual-piece stores subtract its high parts. #}
 {{ ptr('LR1',9) }}
 {% for i in range(3) %}
 LD.MULT R0 LR1 {{ tmp }} ;;
 {{ ve('ADD.FIRST' if loop.first else 'ADD') }} ; INC LR1 1 ;;
 {% endfor %}
 {{ store('LR1',f,'rsqrt') }} ;;
 {{ newton(1) }}
 {{ newton(3) }}

 {{ ptr('LR4',32) }}
 SET LR15 {{ cr.tiles }} ; SET LR6 {{ cr.tiles }} ;;
 ADD LR6 LR6 {{ cr.tiles }} ;;
 ADD LR6 LR6 {{ cr.tiles }} ;;
 SET LR7 LR6 ;;
affine_tile:
 SET LR5 LR7 ;;
 {% for i in range(3) %}
 {{ ptr('LR1',12) }}
 LD.MULT R0 LR5 {{ cr.b }} ;;
 {% for j in range(3) %}
 LD.MULT.CYCLIC LR1 {{ tmp }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i==0 and j==0 %}.FIRST{% endif %} ; INC LR1 1 {% if loop.last %}; INC LR5 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 {{ ptr('LR1',24) }}
 {{ encode('LR1',3) }}
 {% for i in range(3) %}
 LD.MULT R0 LR4 {{ tmp }} ;;
 {{ ptr('LR1',24) }}
 {% for j in range(3) %}
 LD.MULT.CYCLIC LR1 {{ tmp }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if i==0 and j==0 %}.FIRST{% endif %} ; INC LR1 1 {% if loop.last %}; INC LR4 1{% endif %} ;;
 {% endfor %}
 {% endfor %}
 ADD LR5 LR7 LR6 ;;
 {% for i in range(3) %}
 LD.MULT R0 LR5 {{ cr.b }} ;;
 {{ ve('ADD') }} ; INC LR5 1 ;;
 {% endfor %}
 DEC LR15 1 ;;
 BEQ LR15 CR0 output_tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ; INC LR7 3 ; B affine_tile ;;
output_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ t }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ; ADD LR2 LR2 LR12 ; DEC LR9 1 ;;
 BNE LR9 CR0 row ;;
 HALT ;;
