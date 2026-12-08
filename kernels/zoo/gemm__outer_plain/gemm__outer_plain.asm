{# Output channels occupy the lanes; input rows retain the producer layout. #}
 SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR11 CR0 ;;
 SET LR12 {{ cr.batch_count }} ; SET LR3 CR0 ; SET LR14 CR0 ;;
 INC LR14 127 ;;
batch:
 SET LR8 CR0 ; SET LR13 {{ cr.rows }} ;;
row:
 SET LR6 {{ cr.minusone }} ; SET LR10 {{ cr.blocks }} ;;
block:
 ADD LR2 LR11 LR8 ; SET LR4 LR6 ;;
 SUB LR2 LR2 {{ cr.width }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR7 {{ cr.k }} ;;
dot:
 LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.width }} ;;
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 1 ; BNE LR7 CR1 dot ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
dot_last:
 BEQ LR10 CR1 store_tail ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR4 1 ; DEC LR10 1 ;;
 SET LR6 LR4 ; B block ;;
store_tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
 DEC LR13 1 ; BEQ LR13 CR1 batch_end ;;
 INC LR3 1 ; BLT.S LR3 LR14 row ;;
 SET LR3 CR0 ; INC LR8 1 ; B row ;;
batch_end:
 ADD LR11 LR11 {{ cr.batch_stride }} ; SET LR3 CR0 ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
 HALT ;;
