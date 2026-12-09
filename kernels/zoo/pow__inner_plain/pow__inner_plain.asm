 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
row:
 SET LR2 CR0 ;;
block:
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
 LD.MULT R0 LR0 {{ cr.in0 }} ;;
 MULT.RC.VV LR3 R0 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 INC LR2 1 ;;
 BEQ LR2 {{ cr.width }} last ;;
 ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
 INC LR0 1 ; B block ;;
last:
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
 INC LR0 1 ; INC LR1 1 ;;
 BLT.S LR1 {{ cr.in0_d0 }} row ;;
 HALT ;;
