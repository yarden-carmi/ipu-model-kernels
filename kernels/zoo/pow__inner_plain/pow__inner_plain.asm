 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
 SET LR4 CR0 ;;
chunk:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 INC LR4 1 ;;
 BEQ LR4 {{ cr.chunks }} last ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 BLT.S LR4 {{ cr.chunks }} chunk ;;
last:
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; INC LR2 1 ;;
 BLT.S LR2 {{ cr.in0_d0 }} row ;;
 HALT ;;
