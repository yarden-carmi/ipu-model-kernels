 SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
row:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 INC LR2 1 ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 BNE LR2 {{ cr.chunks }} full_store ;;
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR2 CR0 ;;
 BEQ CR0 CR0 next ;;
full_store:
 ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
next:
 INC LR1 1 ;;
 BLT.S LR1 {{ cr.rows }} row ;;
 HALT ;;
