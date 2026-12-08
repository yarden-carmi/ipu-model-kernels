{% macro mac() %}
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
 SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
 SET LR10 {{ lr.rows }} ;;
row:
 SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.blocks }} ;;
tile:
 SET LR2 LR8 ; SET LR7 {{ cr.chunks }} ;;
 DEC LR2 1 ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
{% if k >= 128 %}
chunk:
 SET LR3 {{ cr.minusone }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
 {% for i in range(32) %}
 {{ mac() }} ;; {{ mac() }} ;; {{ mac() }} ;; {{ mac() }} ;;
 {% endfor %}
 DEC LR7 1 ; BNE LR7 CR1 chunk ;;
{% endif %}
{% if k % 128 %}
 SET LR3 {{ cr.minusone }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
 {% if k % 128 <= 32 %}
 {% for i in range(k % 128) %}{{ mac() }} ;;{% endfor %}
 {% else %}
partial:
 {{ mac() }} ; BLT.S LR3 {{ cr.last_tail }} partial ;;
 {% endif %}
{% endif %}
 DEC LR4 1 ; DEC LR6 1 ;;
 BEQ LR6 CR0 last_tile ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
 ADD LR8 LR8 {{ cr.width }} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
 HALT ;;
