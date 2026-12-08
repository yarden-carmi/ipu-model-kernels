 SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 {{ cr.minusone }} ;;
 SET LR10 CR0 ;;
 SET LR14 CR0 ;;
 INC LR14 128 ;;
 INC LR10 {{ in0_d0 }} ;;
batch:
 SET LR8 {{ cr.minusone }} ; SET LR11 {{ cr.rows }} ; SET LR3 LR12 ;;
 SET LR1 CR0 ;;
row:
 SET LR4 CR0 ; SET LR6 {{ cr.blocks }} ;;
tile:
 SET LR2 LR8 ; SET LR7 {{ cr.chunks }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
 INC LR4 1 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
 {# LR8 is one before the first row, so correct the first load separately. #}
 INC LR2 1 ;;
 LD.MULT R0 LR2 {{ cr.in0 }} ;;
dot:
 MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 1 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.width }} ; BEQ LR7 CR1 dot_end ;;
 LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
 LD.MULT R0 LR2 {{ cr.in0 }} ; B dot ;;
dot_end:
 DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; B tile ;;
last_tile:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; DEC LR11 1 ; BEQ LR11 CR1 next_batch ;;
 INC LR3 {{ in0_d0 }} ; INC LR1 1 ;;
 {% if in0_d0 * 64 > 128 %}
 {# A packed group may span multiple rows. #}
 {% endif %}
 {% if in0_d0 > 1 %}
 {# Cross a physical row within the packed group. #}
 BLT.S LR3 LR14 no_cross ;;
 INC LR8 1 ; DEC LR3 128 ;;
no_cross:
 {% endif %}
 BLT.S LR1 {{ cr.last_tail }} row ;;
 SET LR1 CR0 ; SET LR3 LR12 ; ADD LR8 LR8 {{ cr.batch_stride }} ;;
 {% if in0_d0 >= 2 %} DEC LR8 {{ (in0_d0 * 64) // 128 }} ; {% endif %} B row ;;
next_batch:
 INC LR12 1 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
 HALT ;;
