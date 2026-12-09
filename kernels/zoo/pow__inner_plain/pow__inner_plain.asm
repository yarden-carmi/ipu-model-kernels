 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.rows }} ;;
 SET LR3 {{ cr.blocks }} ; SET LR4 CR0 ;;
loop:
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
 LD.MULT R0 LR0 {{ cr.in0 }} ;;
 MULT.RC.VV LR4 R0 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 BEQ LR3 CR1 last ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 B next ;;
last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR3 {{ cr.blocks }} ;;
 INC LR3 1 ;;
next:
 INC LR0 1 ; INC LR1 1 ; DEC LR3 1 ;;
 DEC LR2 1 ;;
 BNE LR2 CR0 loop ;;
 HALT ;;
