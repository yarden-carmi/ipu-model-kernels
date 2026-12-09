 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.rows }} ;;
row:
 SET LR3 {{ cr.chunks }} ;;
chunk:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 BNE LR3 CR1 full_store ;;
 ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ CR0 CR0 stored ;;
full_store:
 ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
 INC LR1 1 ; DEC LR3 1 ; BNE LR3 CR1 chunk ;;
 DEC LR2 1 ; BNE LR2 CR1 row ;;
 HALT ;;
