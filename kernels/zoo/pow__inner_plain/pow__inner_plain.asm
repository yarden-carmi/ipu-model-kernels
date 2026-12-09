 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR4 CR0 ;;
loop:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 INC LR3 1 ;;
 BEQ LR3 {{ cr.row_width }} last ;;
 ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 B next ;;
last:
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 SET LR3 CR0 ;;
next:
 INC LR1 1 ; INC LR2 1 ; INC LR4 1 ;;
 BLT.S LR4 {{ cr.rows }} loop ;;
 HALT ;;
