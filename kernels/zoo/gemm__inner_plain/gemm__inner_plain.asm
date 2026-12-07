{% macro mac(i) %}
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1{% if i < 127 %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endif %} ;;
{% endmacro %}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 DEC LR2 1 ; SET LR8 {{ cr.rows }} ;;
row:
 SET LR9 {{ cr.tiles }} ; SET LR10 CR0 ;;
tile:
 SET LR4 LR10 ; SET LR5 LR1 ; SET LR6 {{ cr.blocks }} ;;
 DEC LR4 1 ; DEC LR5 1 ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ;;
block:
 SET LR3 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 DEC LR3 1 ;;
{% for i in range(32) %}
 {{ mac(i*4) }}{{ mac(i*4+1) }}{{ mac(i*4+2) }}{{ mac(i*4+3) }}
{% endfor %}
 DEC LR6 1 ;;
 BEQ LR6 CR0 store ; LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ;;
 B block ;;
store:
 INC LR2 1 ; DEC LR9 1 ; ADD LR10 LR10 {{ cr.wstep }} ;;
 {% if n % 128 %}
 BNE LR9 CR0 store_full ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B next_row ;;
store_full:
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BNE LR9 CR0 tile ;;
next_row:
 ADD LR1 LR1 {{ cr.blocks }} ; DEC LR8 1 ; BNE LR8 CR0 row ;;
 HALT ;;
