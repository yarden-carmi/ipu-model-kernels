 SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 {{ cr.dest }} ;;
 SET LR2 {{ cr.minus_one }} ;;
 LD.MULT R0 LR0 {{ cr.operand }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 BGE.S LR1 {{ cr.limit }} last ;;
loop:
 MULT.RC.VE LR0 LR0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR1 1 ;;
 ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR1 {{ cr.limit }} loop ;;
last:
 MULT.RC.VE LR0 LR0 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
 ACTIVATE.QUANTIZE identity {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
 HALT ;;
