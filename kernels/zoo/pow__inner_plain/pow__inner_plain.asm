 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 {{ cr.rows }} ;;
row:
 SET LR4 {{ cr.chunks }} ;;
chunk:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 DEC LR4 1 ;;
 BEQ LR4 CR0 last ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; B chunk ;;
last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; DEC LR3 1 ;;
 INC LR1 1 ; BNE LR3 CR0 row ;;
 HALT ;;
