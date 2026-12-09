 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.rows }} ;;
 SET LR3 {{ cr.width }} ;;
loop:
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
 MULT.RC.VS LR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 DEC LR3 1 ;;
 BEQ LR3 CR0 tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
 INC LR0 1 ; DEC LR2 1 ;;
 BNE LR2 CR0 loop ;;
 BEQ CR0 CR0 done ;;
tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
 INC LR0 1 ; DEC LR2 1 ; SET LR3 {{ cr.width }} ;;
 BNE LR2 CR0 loop ;;
done:
 HALT ;;
