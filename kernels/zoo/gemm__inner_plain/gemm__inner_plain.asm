{% set f = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set q = cr.qf_affine ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set T = s0_n // 128 %}
{% macro at(r, n) %}
 SET {{ r }} CR0 ;;
 {% for i in range(0,n,128) %}INC {{ r }} {{ [128,n-i]|min }} ;;{% endfor %}
{% endmacro %}
{% macro ve(op='ADD',fmt=q) %}MULT.VE LR0 CR1 0 LR0 {{ f }} {{ fmt }} ; ACC.{{ op }}{% endmacro %}
{% macro cv(slot,op='ADD',scalar='CR1') %}MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ f }} {{ q }} ; ACC.{{ op }}{% endmacro %}
{% macro vv(slot,op='ADD') %}MULT.RC.VV {{ slot }} R0 0 LR0 {{ f }} {{ q }} ; ACC.{{ op }}{% endmacro %}
{% macro save(base,r,ds=f) %}
 ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ base }} {{ r }} ;;
 LD.MULT R0 {{ r }} {{ base }} ;;
 {{ ve('SUB') }} ; INC {{ r }} 1 ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ base }} {{ r }} ;;
{% endmacro %}
{% macro addpair(base,r,op='ADD') %}
 LD.MULT R0 {{ r }} {{ base }} ;;
 {{ ve(op) }} ; INC {{ r }} 1 ; LD.MULT R0 {{ r }} {{ base }} ;;
 {{ ve() }} ;;
{% endmacro %}
{# Average a scalar reduction in accumulator lane zero. #}
{% macro average() %}
 {{ at('LR10',2*T+4) }}
 {{ save(cr.tmp,'LR10',one) }}
 {{ at('LR11',6*T) }}
 LD.MULT.CYCLIC LR11 {{ cr.affine }} LR0 ; DEC LR10 1 ;;
 INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.affine }} LR1 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ cv('LR0','ADD.FIRST','LR0') }} ;;
 {{ cv('LR1','ADD','LR0') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ cv('LR0','ADD','LR0') }} ;;
 {{ cv('LR1','ADD','LR0') }} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 {{ at('LR1',128) }}
 SET LR10 CR0 ;; DEC LR10 1 ;;
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR10 ; INC LR10 1 ;;
 {% endfor %}
row:
 SET LR5 CR0 ;;
tile:
 MULT.EE LR0 CR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
 BEQ LR15 CR0 begin_dot ;;
 {{ at('LR10',2) }}
 BEQ LR15 LR10 begin_dot ;;
 ADD LR10 LR3 LR3 ;
 LD.MULT R0 LR10 {{ cr.partial }} ;;
 {{ ve('ADD.FIRST') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.partial }} ;;
 {{ ve() }} ;;
begin_dot:
 SET LR6 LR2 ; SET LR4 LR5 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
 DEC LR6 1 ;;
 {{ at('LR7',s0_k // 128) }}
 {% macro dot(count,tag) %}
 LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ; SET LR8 CR0 {% if count > 1 %}; SET LR9 CR0{% endif %} ;;
 {% if count > 1 %}
 DEC LR8 1 {% if count == 2 %}; DEC LR9 1{% elif count > 3 %}; INC LR9 {{ count-3 }}{% endif %} ;;
 {{ tag }}:
 MULT.RC.VE LR0 LR8 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 {{ T }} ; INC LR8 1 ; BLT.S LR8 LR9 {{ tag }} ;;
 INC LR8 1 ;;
 {% endif %}
 MULT.RC.VE LR0 LR8 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ;;
 {% endmacro %}
 {% if s0_k >= 128 %}
 full_chunk:
 {{ dot(128,'full_lane') }}
 DEC LR7 1 ; BEQ LR7 CR1 full_done ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 {{ T }} ; B full_chunk ;;
 full_done:
 {% endif %}
 {% if s0_k % 128 %}
 {% if s0_k >= 128 %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 {{ T }} ;;{% endif %}
 {{ dot(s0_k % 128,'tail_lane') }}
 {% endif %}
 BLT.S CR1 LR15 save_partial ;;
 {% if s0_bias %}
 ADD LR10 LR5 LR5 ;;
 {{ addpair(cr.affine,'LR10') }}
 {% endif %}
 LD.MULT R0 LR3 {{ cr.in1 }} ; ADD LR10 LR5 LR5 ;;
 {{ ve('ADD',qr) }} ;;
 {{ save(cr.tmp,'LR10') }}
 B next_tile ;;
save_partial:
 ADD LR10 LR3 LR3 ;;
 {{ save(cr.partial,'LR10') }}
next_tile:
 INC LR3 1 ; INC LR5 1 ; SET LR10 CR0 ;;
 INC LR10 {{ T }} ;;
 BLT.S LR5 LR10 tile ;;
 ADD LR2 LR6 CR1 ; BLT.S CR1 LR15 next_row ;;

{# Reduce the residual row, then center it before reducing its squares. #}
 {% for i in range(2*T) %}
 {{ at('LR10',i) }}
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ f }} ;;
 {% endfor %}
 {{ average() }}
 {{ at('LR10',2*T) }}
 {{ save(cr.tmp,'LR10') }}
 DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR1 ;;
 {% for i in range(T) %}
 {{ at('LR10',2*i) }}
 {{ addpair(cr.tmp,'LR10','ADD.FIRST') }}
 {{ cv('LR0','SUB') }} ; DEC LR10 1 ;;
 {{ cv('LR1','SUB') }} ;;
 {{ save(cr.tmp,'LR10') }}
 {% endfor %}
 {{ at('LR10',0) }}
 {% for i in range(T) %}
 LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ f }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {% for j in range(2) %}
 MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ;;
 {% endfor %}
 LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR10 1 ;;
 {% endfor %}
 {{ average() }}
 {{ at('LR11',6*T+2) }}
 LD.MULT R0 LR11 {{ cr.affine }} ; SET LR10 CR0 ;;
 INC LR10 {{ 2*T+2 }} ; {{ ve() }} ; ACTIVATE.QUANTIZE rsqrt {{ f }} {{ q }} {{ cr.tmp }} LR10 ;;
 {# One Newton correction: seed + seed * (1 - variance * seed²) / 2. #}
 {{ at('LR10',2*T+4) }}
 {{ save(cr.tmp,'LR10') }}
 {{ at('LR10',2*T+2) }}
 LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR1 ;;
 MULT.RC.VS LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR10 4 ;;
 {{ save(cr.tmp,'LR10') }}
 DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ; INC LR11 1 ;;
 {{ at('LR12',256) }}
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR12 ;;
 DEC LR10 3 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ vv('LR0','ADD.FIRST') }} ;;
 {{ vv('LR12') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ vv('LR0') }} ;;
 {{ vv('LR12') }} ;;
 {# Negate the product by subtracting it from one via a saved pair. #}
 DEC LR10 1 ;;
 {{ save(cr.tmp,'LR10') }}
 LD.MULT R0 LR11 {{ cr.affine }} ;;
 {{ ve('ADD.FIRST') }} ;;
 {{ at('LR13',384) }}
 LD.MULT.CYCLIC LR11 {{ cr.affine }} LR13 ; DEC LR10 1 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ vv('LR13','SUB') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ vv('LR13','SUB') }} ;;
 ACTIVATE.QUANTIZE identity {{ f }} {{ q }} {{ cr.tmp }} LR10 ;;
 LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ vv('LR1','ADD.FIRST') }} ;;
 {{ cv('LR1') }} ;;
 {{ at('LR10',2*T+2) }}
 {{ save(cr.tmp,'LR10') }}
 DEC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR1 ;;

 SET LR14 LR3 ; SET LR5 CR0 ;; DEC LR14 {{ T+1 }} ;;
output_tile:
 ADD LR10 LR5 LR5 ; SET LR11 LR5 ;;
 ADD LR11 LR11 LR11 ;;
 INC LR11 {{ 2*T }} ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR12 ;;
 INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR13 ;;
 LD.MULT R0 LR11 {{ cr.affine }} ;;
 {{ vv('LR0','ADD.FIRST') }} ;;
 {{ vv('LR1') }} ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.affine }} ;;
 {{ vv('LR0') }} ;;
 {{ vv('LR1') }} ;;
 {{ at('LR10',2*T+4) }}
 {{ save(cr.tmp,'LR10') }}
 DEC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ vv('LR12','ADD.FIRST') }} ;;
 {{ vv('LR13') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
 {{ vv('LR12') }} ;;
 {{ vv('LR13') }} ; INC LR11 {{ 2*T-1 }} ;;
 {{ addpair(cr.affine,'LR11') }}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ qo }} {{ cr.out0 }} LR14 ; INC LR14 1 ; INC LR5 1 ;;
 ADD LR10 LR14 CR1 ;; BLT.S LR10 LR3 output_tile ;;
next_row:
 BLT.S LR3 {{ cr.rows }} row ;;
 HALT ;;
