 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.rows }} ;;
row:
 SET LR3 {{ cr.tiles }} ;;
tile:
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if out0_d1 % 128 %}
 BEQ LR3 CR1 last_tile ;;
{% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; DEC LR3 1 ; BNE LR3 CR1 tile ;;
{% if out0_d1 % 128 %}
 B row_done ;;
last_tile:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
row_done:
{% endif %}
 DEC LR2 1 ; BNE LR2 CR1 row ;;
 HALT ;;
