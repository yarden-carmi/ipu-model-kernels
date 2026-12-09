 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
 SET LR3 CR0 ;;
chunk:
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR2 ;;
 MULT.RC.VS LR2 0 LR2 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ;;
 BLT.S LR3 {{ cr.chunks }} full_store ;;
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
 INC LR0 1 ; INC LR1 1 ;;
 BLT.S LR1 {{ cr.rows }} row ;;
 B done ;;
full_store:
 ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
 INC LR0 1 ; B chunk ;;
done:
 HALT ;;
