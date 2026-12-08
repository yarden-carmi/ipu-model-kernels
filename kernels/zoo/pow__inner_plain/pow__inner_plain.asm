 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
 SET LR3 CR0 ;;
chunk:
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
 MULT.RC.VS LR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.chunks }} full_store ;;
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
 BEQ CR0 CR0 next ;;
full_store:
 ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
next:
 INC LR0 1 ;;
 BLT.S LR3 {{ cr.chunks }} chunk ;;
 INC LR2 1 ;;
 BLT.S LR2 {{ cr.in0_d0 }} row ;;
 HALT ;;
