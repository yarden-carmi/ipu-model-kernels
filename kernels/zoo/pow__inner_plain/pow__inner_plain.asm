 {# Walk the input layout row by row; the final chunk of each logical row uses the output tail mask.
    Both multiply operands use the input format, independently of the output store format. #}
 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.in0_d0 }} ;;
outer:
 SET LR3 {{ cr.width }} ;;
inner:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 LD.MULT R0 LR1 {{ cr.in0 }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
  BNE LR3 CR1 full_store ;;
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
  BEQ CR0 CR0 stored ;;
full_store:
  ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
stored:
 INC LR1 1 ; DEC LR3 1 ; BNE LR3 CR1 inner ;;
 DEC LR2 1 ; BNE LR2 CR1 outer ;;
 HALT ;;
