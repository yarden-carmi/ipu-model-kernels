 SET LR0 CR0 ; SET LR15 CR0 ; SET LR8 CR0 ;;
 SET LR12 {{ cr.batch_count }} ; SET LR14 {{ cr.minusone }} ;;
 INC LR15 128 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR15 ;;
batch:
 SET LR9 LR1 ; SET LR6 CR0 ;;
channel:
 SET LR10 {{ cr.width }} ; SET LR11 CR0 ; SET LR7 LR6 ;;
 INC LR7 1 ;;
tile:
 SET LR2 LR8 ; SET LR4 LR7 ;;
 LD.MULT R0 LR7 {{ cr.w }} ; ADD LR2 LR2 LR11 ; INC LR4 1 ;;
 SUB LR2 LR2 {{ cr.width }} ;;
 MULT.RC.VE LR15 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.w }} ; SET LR3 {{ cr.minusone }} ; SET LR13 {{ cr.k }} ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }} ;;
dot:
 BEQ LR13 CR1 finaldot ;;
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.width }} ; INC LR3 1 ; DEC LR13 1 ; BNE LR3 {{ cr.lane_end }} dot ;;
 SET LR3 {{ cr.minusone }} ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ; B dot ;;
finaldot:
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
enddot:
 DEC LR10 1 ; BEQ LR10 CR1 lasttile ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ; INC LR11 1 ; B tile ;;
lasttile:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; INC LR14 1 ; ADD LR6 LR6 LR5 ; DEC LR9 1 ; BNE LR9 CR1 channel ;;
 ADD LR8 LR8 {{ cr.batch_stride }} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
 HALT ;;
