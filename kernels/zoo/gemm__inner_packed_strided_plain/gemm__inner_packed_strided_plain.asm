{% set f = cr.work ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set q = cr.work ~ '.H' %}
{% macro ve(op='ADD', first=false, fmt=q, scalar='CR1') %}
 MULT.VE LR0 {{ scalar }} 0 LR0 {{ f }} {{ fmt }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro rc(slot, op='ADD', first=false, rhs='CR1') %}
 MULT.RC.{{ 'VE' if rhs == 'CR1' else 'VV' }} {{ slot }} {{ rhs }} 0 LR0 {{ f }} {{ q }} ; ACC.{{ op }}{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro save(idx, act='identity') %}
 ACTIVATE.QUANTIZE {{ act }} {{ f }} {{ q }} {{ cr.tmp }} {{ idx }}
{%- endmacro %}
{% macro split(idx) %}
 {{ save(idx) }} ;;
 LD.MULT R0 {{ idx }} {{ cr.tmp }} ;;
 {{ ve('SUB') }} ; INC {{ idx }} 1 ; {{ save(idx) }} ;;
{% endmacro %}
{% macro weights(scalar, first=false, more=true) %}
 {% for p in range(2) %}
 MULT.RC.VE LR0 {{ 'LR11' if p and scalar == 'LR3' else scalar }} 0 LR0 {{ f }} {{ qi }} ; ACC.ADD{% if first and not p %}.FIRST{% endif %} ; INC LR4 1{% if not p or more %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %}{% if p and scalar == 'LR3' %} ; SET LR11 LR3 ; INC LR3 1{% endif %} ;;
 {% endfor %}
{% endmacro %}
{# Convert a reduced scalar sum to a broadcast average. The two saved
   sum pieces and three reciprocal coefficients avoid an early FP8 round. #}
{% macro average() %}
 SET LR1 CR0 ;; {{ split('LR1') }}
 LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR11 LR15 ;;
 LD.MULT.CYCLIC LR11 CR0 LR0 ;;
 INC LR11 1 ; LD.MULT.CYCLIC LR11 CR0 LR2 ;;
 INC LR11 1 ; LD.MULT.CYCLIC LR11 CR0 LR3 ; SET LR1 CR1 ;;
 {% for slot in ['LR0','LR2','LR3'] %}
 MULT.RC.VE {{ slot }} LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %}{% if loop.last %} ; LD.MULT R0 LR1 {{ cr.tmp }}{% endif %} ;;
 {% endfor %}
 {% for slot in ['LR0','LR2','LR3'] %}
 MULT.RC.VE {{ slot }} LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
 {% endfor %}
{% endmacro %}
{% macro reset_chunks() %}
 SET LR9 CR0 ; SET LR10 CR0 ;; INC LR9 16 ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
 SET LR12 CR0 ;;
 {% for i in range(5) %}
 {% if i %}INC LR12 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR12 ;;
 {% endfor %}
row:
 SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ; SET LR12 CR0 ;;
 INC LR12 16 ;;
tile:
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
 {{ weights('CR1',true,false) }}
 SET LR10 {{ cr.pairs }} ; SET LR7 LR6 ;;
 {# The merge view walks flat storage. Even d2 keeps adjacent 2-item
    packs contiguous across head boundaries; both items reuse this load. #}
segment:
 LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR3 CR0 ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
 {% for group in range((2 * in0_d3 + 31) // 32) %}
 {% for j in range([32, 2 * in0_d3 - group * 32] | min) %}
 {{ weights('LR3',false,group * 32 + j + 1 < 2 * in0_d3) }}
 {% endfor %}
 {% endfor %}
 INC LR7 1 ; DEC LR10 1 ; BNE LR10 CR1 segment ;;
 LD.MULT R0 LR5 {{ cr.in1 }} ;;
 {{ ve(fmt=cr.qf_in1 ~ '.L') }} ;;
 {{ split('LR12') }}
 INC LR12 1 ; INC LR5 1 ; DEC LR9 1 ; BNE LR9 CR1 tile ;;

 {# Per-token scratch: two pieces per channel tile, reused for centered x. #}
 SET LR2 CR0 ; SET LR3 CR0 ;; INC LR2 128 ;;
 INC LR3 128 ;; INC LR3 128 ;;
 {{ reset_chunks() }}
 {{ ve(first=true,scalar='CR0') }} ;;
sum_chunks:
 {% for i in range(2) %}
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR9 1 ;;
 {% endfor %}
 INC LR10 1 ;; BLT.S LR10 {{ cr.tiles }} sum_chunks ;;
 {{ average() }}
 SET LR1 CR0 ;; {{ split('LR1') }}
 LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR2 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 {{ reset_chunks() }}
center_chunks:
 SET LR1 LR9 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ ve(first=true) }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
 {{ ve() }} ;;
 {{ rc('LR2','SUB') }} ;;
 {{ rc('LR3','SUB') }} ;;
 {{ split('LR1') }}
 INC LR9 1 ; INC LR10 1 ;; BLT.S LR10 {{ cr.tiles }} center_chunks ;;

 {{ reset_chunks() }}
 {{ ve(first=true,scalar='CR0') }} ;;
variance_chunks:
 LD.MULT R0 LR9 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR2 ;;
 {% for i in range(2) %}
 MULT.RC.VV LR2 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ;;
 {% endfor %}
 MULT.RC.VS LR2 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR9 1 ; INC LR10 1 ;; BLT.S LR10 {{ cr.tiles }} variance_chunks ;;
 {{ average() }}
 LD.MULT R0 LR0 {{ cr.epsilon }} ;;
 {{ ve() }} ; SET LR12 CR0 ;; INC LR12 2 ;; {{ save('LR12','rsqrt') }} ;;
 {# Refine the rounded LUT seed with y + y*(1 - variance*y*y)/2. #}
 SET LR1 CR0 ;; {{ split('LR1') }}
 LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR12 1 ;;
 {{ split('LR12') }}
 LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR2 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
 LD.MULT R0 LR1 {{ cr.epsilon }} ;;
 {{ ve(first=true) }} ; DEC LR12 1 ;;
 LD.MULT R0 LR12 {{ cr.tmp }} ;;
 {{ rc('LR2','SUB',rhs='R0') }} ;;
 {{ rc('LR3','SUB',rhs='R0') }} ; INC LR12 1 ;;
 LD.MULT R0 LR12 {{ cr.tmp }} ;;
 {{ rc('LR2','SUB',rhs='R0') }} ; {{ save('LR1') }} ;;
 LD.MULT R0 LR1 {{ cr.tmp }} ;;
 {{ rc('LR0',first=true,rhs='R0') }} ; {{ save('LR1') }} ;;
 SET LR12 CR1 ;; INC LR12 1 ;;
 LD.MULT R0 LR12 {{ cr.epsilon }} ;;
 {# Both operands are uniform: the half row supplies the scalar. #}
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR2 ;;
 MULT.RC.VE LR2 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
 {{ rc('LR0') }} ; SET LR1 CR0 ;;
 {{ split('LR1') }}
 LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR2 ;;

 SUB LR5 LR5 {{ cr.tiles }} ;; {{ reset_chunks() }}
output_chunks:
 ADD LR11 LR10 LR13 ; ADD LR4 LR10 {{ cr.tiles }} ;;
 LD.MULT R0 LR11 CR0 ;;
 {{ rc('LR0',first=true,rhs='R0') }} ; ADD LR11 LR4 LR13 ;;
 {{ rc('LR2',rhs='R0') }} ; LD.MULT R0 LR11 CR0 ;;
 {{ rc('LR0',rhs='R0') }} ;;
 {{ rc('LR2',rhs='R0') }} ; SET LR1 CR0 ;;
 {{ split('LR1') }}
 LD.MULT R0 LR0 {{ cr.tmp }} ; ADD LR11 LR10 LR14 ;;
 LD.MULT R1 LR1 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {{ rc('LR3',first=true,rhs='R0') }} ;;
 {{ rc('LR3',rhs='R1') }} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR3 ;;
 {{ rc('LR3',rhs='R0') }} ;;
 {{ rc('LR3',rhs='R1') }} ; LD.MULT R0 LR11 CR0 ; INC LR9 1 ;;
 {{ ve() }} ; ADD LR11 LR4 LR14 ; LD.MULT R0 LR11 CR0 ;;
 {{ ve() }} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 INC LR5 1 ; INC LR10 1 ;; BLT.S LR10 {{ cr.tiles }} output_chunks ;;

 ADD LR6 LR6 {{ cr.pairs }} ; BLT.S LR5 {{ cr.end }} row ;;
 HALT ;;
