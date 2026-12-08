 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 INC LR2 1 ;;
 BEQ LR2 {{ cr.width }} last ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 BLT.S LR1 {{ cr.rows }} row ;;
 B end ;;
last:
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ; SET LR2 CR0 ;;
 BLT.S LR1 {{ cr.rows }} row ;;
end:
 HALT ;;
