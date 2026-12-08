 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
 SET LR3 CR0 ;;
chunk:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ;;
 BLT.S LR3 {{ cr.chunks }} full_store ;;
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 BEQ CR0 CR0 next_row ;;
full_store:
 ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 BEQ CR0 CR0 chunk ;;
next_row:
 INC LR2 1 ;;
 BLT.S LR2 {{ cr.in0_d0 }} row ;;
 HALT ;;
