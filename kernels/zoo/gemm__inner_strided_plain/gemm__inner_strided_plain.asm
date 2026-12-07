{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro mac(i) %}
 MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR3 1{% if i != 127 %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 2{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 DEC LR10 1 ;;
 INC LR11 128 ; SET LR9 {{ cr.nm1 }} ; SET LR7 CR0 ;;
 LD.MULT.CYCLIC LR0 {{ cr.w }} LR11 ; INC LR7 1 ;;
channel:
 SET LR0 CR0 ; SET LR13 CR0 ; SET LR6 LR7 ;;
tile:
 SET LR4 LR13 ; SET LR5 {{ cr.Cm1 }} ; LD.MULT R0 LR7 {{ cr.w }} ;;
 MULT.RC.VE LR11 LR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; INC LR7 1 ; DEC LR4 2 ;;
chunk:
 LD.MULT R0 LR7 {{ cr.w }} ; SET LR3 CR0 ;;
 DEC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 2 ; INC LR7 1 ;;
{% for i in range(32) %}{{ mac(i*4) }}{{ mac(i*4+1) }}{{ mac(i*4+2) }}{{ mac(i*4+3) }}{% endfor %}
 DEC LR5 1 ; BNE LR5 CR0 chunk ;;
 ACTIVATE.QUANTIZE identity {{ f }} {{ cr.full }}.H {{ cr.tmp }} LR13 ;;
 SET LR7 LR6 ; INC LR13 1 ; BLT.S LR13 CR1 tile ;;
 {# Transpose the two 128-pixel tiles into sixteen column rows. #}
 SET LR0 {{ cr.src0 }} ; SET LR1 {{ cr.src1 }} ; SET LR2 {{ cr.dst0 }} ;;
 SET LR3 {{ cr.dst1 }} ; SET LR4 CR0 ; SET LR5 CR1 ;;
 SET LR8 CR0 ; SET LR12 CR0 ; ADDBI LRD2 8 ;;
 LD.MULT R0 LR4 {{ cr.tmp }} ;;
scatter:
 MULT.VE LR8 CR1 0 LR8 {{ f }} {{ cr.full }}.H ; ACC.RESHAPE LRD0 LRD2 0 ; LD.MULT R0 LR5 {{ cr.tmp }} ; ADDBI LRD2 -8 ;;
 MULT.VE LR8 CR1 0 LR8 {{ f }} {{ cr.full }}.H ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD2 8 ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ qo }} {{ cr.out0 }} LR10 ; LD.MULT R0 LR4 {{ cr.tmp }} ; ADDBI LRD0 1 ; INC LR10 1 ; INC LR12 1 ; BLT.S LR12 LR15 scatter ;;
 {# Advance to the next channel's bias row. #}
 ADD LR7 LR6 LR14 ; DEC LR9 1 ; BNE LR9 CR0 channel ;;
 HALT ;;
