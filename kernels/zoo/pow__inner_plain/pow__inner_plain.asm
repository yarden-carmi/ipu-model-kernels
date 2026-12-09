 SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 {{ cr.out0_d0 }} ;;
outer:
 SET LR4 {{ cr.chunks }} ;;
inner:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 BEQ LR4 CR1 last ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 INC LR1 1 ; INC LR2 1 ; DEC LR4 1 ;;
 B inner ;;
last:
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
 INC LR1 1 ; INC LR2 1 ; DEC LR3 1 ;;
 BNE LR3 CR0 outer ;;
 HALT ;;
