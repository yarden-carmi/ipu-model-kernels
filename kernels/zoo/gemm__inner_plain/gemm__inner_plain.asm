 SET LR0 CR0 ; SET LR7 {{ cr.minusone }} ; SET LR15 {{ cr.batch_count }} ;;
 SET LR14 CR0 ;;
batch:
 SET LR10 CR0 ; SET LR4 {{ lr.n }} ;;
 INC LR10 2 ;;
channel:
 SET LR8 LR14 ; SET LR13 {{ cr.tiles }} ;;
tile:
 SET LR1 CR0 ; SET LR9 {{ cr.tile_rows }} ;;
 {% if in0_d1 % 128 %}
 BNE LR13 CR1 rows_start ;;
 SET LR9 {{ cr.row_tail }} ;;
 {% endif %}
rows_start:
 LD.MULT R0 LR0 {{ cr.w }} ;;
 LD.MULT.CYCLIC LR0 {{ cr.w }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
row:
 SET LR2 LR8 ; SET LR3 LR10 ; SET LR12 CR1 ;;
 DEC LR2 1 ; LD.MULT R0 LR3 {{ cr.w }} ;;
 LD.MULT.CYCLIC LR12 {{ cr.w }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ;;
 SET LR6 {{ cr.width }} ;;
dot:
 LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; DEC LR6 1 ; BNE LR6 CR1 dot ;;
 ADD LR8 LR8 {{ cr.width }} ; INC LR1 1 ; DEC LR9 1 ; BNE LR9 CR1 row ;;
 {% if in0_d1 % 128 %}
 BNE LR13 CR1 store_full ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; B stored ;;
store_full:
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
stored:
 DEC LR13 1 ; BNE LR13 CR1 tile ;;
 SET LR10 LR3 ; DEC LR4 1 ;;
 INC LR10 1 ; BNE LR4 CR0 channel ;;
 ADD LR14 LR14 {{ cr.batch_stride }} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
 HALT ;;
