 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
 SET LR3 CR0 ;;
block:
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
 MULT.RC.VS LR2 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 INC LR3 1 ;;
 BEQ LR3 {{ cr.blocks }} last ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
 B next ;;
last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
next:
 INC LR0 1 ;;
 BLT.S LR3 {{ cr.blocks }} block ;;
 INC LR1 1 ;;
 BLT.S LR1 {{ cr.rows }} row ;;
 HALT ;;
