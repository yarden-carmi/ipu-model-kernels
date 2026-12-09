{# Dot each input row against one channel, accumulating into the output's row lanes. #}
 SET LR0 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
 SET LR12 {{ cr.minusone }} ; SET LR13 {{ cr.batch_count }} ; DEC LR11 1 ;;
batch:
 SET LR14 CR0 ; SET LR15 {{ cr.n }} ;;
channel:
 SET LR8 LR10 ; SET LR9 {{ cr.tiles }} ;;
tile:
 LD.MULT.CYCLIC LR14 {{ cr.w }} LR0 ; SET LR1 CR0 ; SET LR6 CR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR8 ; INC LR6 128 ;;
 {% if in0_d1 % 128 %}
 BNE LR9 CR1 full_tile ;;
 SET LR6 {{ cr.row_tail }} ;;
full_tile:
 SET LR2 LR8 ;;
 {% endif %}
row:
 {% if (k + 127) // 128 <= 32 %}
 SET LR3 LR14 ; SET LR4 LR2 ;;
 INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ;;
 {% for i in range((k + 127) // 128) %}
 LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR3 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; INC LR4 1 {% if not loop.last %}; LD.MULT R0 LR3 {{ cr.w }}{% endif %} ;;
 {% endfor %}
 {% else %}
 SET LR3 LR14 ; SET LR4 LR2 ; SET LR5 {{ cr.width }} ;;
chunk:
 INC LR3 1 ; LD.MULT R0 LR3 {{ cr.w }} ;;
 LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; INC LR4 1 ; DEC LR5 1 ; BNE LR5 CR1 chunk ;;
 {% endif %}
 INC LR1 1 ; ADD LR2 LR2 {{ cr.width }} ; DEC LR6 1 ; BNE LR6 CR1 row ;;
 DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; SET LR8 LR2 ; B tile ;;
last_tile:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; ADD LR14 LR14 {{ cr.weight_pitch }} ; DEC LR15 1 ; BNE LR15 CR1 channel ;;
 SET LR10 LR2 ; DEC LR13 1 ; BNE LR13 CR1 batch ;;
 HALT ;;
