 SET LR0 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
 SET LR9 {{ cr.batch_count }} ; DEC LR5 1 ;;
batch:
 SET LR8 LR12 ; SET LR3 CR0 ; SET LR10 {{ cr.msize }} ;;
row:
 SET LR4 CR0 ; SET LR6 {{ cr.blocks }} ;;
 DEC LR4 1 ;;
block:
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR7 {{ cr.kcount }} ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR7 1 ;;
 BEQ LR7 CR0 last_lane ;;
lane:
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.tiles }} ;;
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR7 1 ; BNE LR7 CR1 lane ;;
last_lane:
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
 DEC LR6 1 ;;
 BEQ LR6 CR0 last_block ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B block ;;
last_block:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR3 1 ; DEC LR10 1 ;;
 BEQ LR10 CR0 next_batch ;;
 BNE LR3 {{ cr.lanes }} row ;;
 SET LR3 CR0 ; INC LR8 1 ; B row ;;
next_batch:
 ADD LR12 LR12 {{ cr.batch_stride }} ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
 HALT ;;
