 SET LR0 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
 DEC LR11 1 ; SET LR14 {{ cr.batch_count_out }} ;;
batch:
 SET LR13 LR11 ; SET LR12 {{ cr.rowcount }} ;;
row:
 SET LR10 CR0 ; SET LR9 {{ cr.blocks }} ;;
block:
 LD.MULT.CYCLIC LR10 {{ cr.w }} LR0 ;;
 MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; SET LR6 CR0 ;;
 DEC LR6 1 ; SET LR5 CR0 ;;
 INC LR5 128 ;;
 {% if n % 128 %}
 BNE LR9 CR1 channels ;;
 SET LR5 {{ cr.last_channels }} ;;
 {% endif %}
channels:
 SET LR2 LR8 ; SET LR4 LR10 ;;
 DEC LR2 1 ; DEC LR4 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 {% if (k+127)//128 <= 32 %}
 {% for c in range((k+127)//128) %}
 LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L {% if c == 0 %}; INC LR6 1{% endif %}{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% else %} ; ADD LR10 LR10 {{ cr.chunk_count }} ; DEC LR5 1 ; BNE LR5 CR1 channels{% endif %} ;;
 {% endfor %}
 {% else %}
 SET LR3 {{ cr.chunk_count }} ; INC LR6 1 ;;
chunk:
 LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
 DEC LR3 1 ; BEQ LR3 CR1 chunk_last ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; B chunk ;;
 chunk_last:
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ;;
 ADD LR10 LR10 {{ cr.chunk_count }} ; DEC LR5 1 ; BNE LR5 CR1 channels ;;
 {% endif %}
 DEC LR9 1 ; BEQ LR9 CR1 last_block ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; B block ;;
last_block:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; ADD LR8 LR8 {{ cr.width }} ; DEC LR12 1 ;;
 ADD LR13 LR13 {{ cr.out_step }} ; BNE LR12 CR0 row ;;
 ADD LR11 LR11 {{ cr.blocks }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
 HALT ;;
