 SET LR0 CR0 ; SET LR1 {{ cr.minusone }} ; SET LR2 {{ cr.rows }} ;;
row:
 SET LR3 {{ cr.chunks }} ;;
chunk:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 {% if in0_d1 % 128 %}
 BEQ LR3 CR1 last ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 B next ;;
 {% if in0_d1 % 128 %}
last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 {% endif %}
next:
 DEC LR3 1 ; BNE LR3 CR1 chunk ;;
 DEC LR2 1 ; BNE LR2 CR1 row ;;
 HALT ;;
