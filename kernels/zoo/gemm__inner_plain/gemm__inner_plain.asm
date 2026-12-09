 SET LR0 CR0 ; SET LR8 CR0 ; SET LR13 CR0 ;;
 DEC LR13 1 ; SET LR14 {{ cr.batch_count_out }} ; SET LR4 CR0 ;;
 INC LR4 127 ;;
batch:
 SET LR12 {{ cr.rowcount }} ; SET LR11 CR0 ; SET LR6 CR0 ;;
 DEC LR6 1 ; INC LR11 16 ;;
row:
 SET LR10 CR0 ; SET LR9 {{ cr.channels }} ;;
 DEC LR10 1 ;;
channel:
 LD.MULT R0 LR10 {{ cr.w }} ; INC LR10 1 ; INC LR6 1 ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.full }}.L ; SET LR2 LR8 ; SET LR5 {{ cr.chunk_count }} ;;
 DEC LR2 1 ;;
chunk:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 LD.MULT R0 LR10 {{ cr.w }} ; INC LR10 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; DEC LR5 1 ; BNE LR5 CR1 chunk ;;
 DEC LR9 1 ; BNE LR6 LR4 not_full ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; SET LR6 CR0 ;;
 DEC LR6 1 ;;
not_full:
 BNE LR9 CR0 channel ;;
 ADD LR8 LR8 {{ cr.width }} ; DEC LR12 1 ; DEC LR11 1 ;;
 BEQ LR12 CR0 batch_end ;;
 BNE LR11 CR0 row ;;
 {% if (n * 16) % 128 %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.group_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; SET LR6 CR0 ;;
 DEC LR6 1 ;;
 {% endif %}
 INC LR11 16 ; B row ;;
batch_end:
 {% if (n * ((out0_d1 - 1) % 16 + 1)) % 128 %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.final_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ;;
 {% endif %}
 {% if out0_d1 % 16 %}
 ADD LR13 LR13 {{ cr.group_skip }} ;;
 {% endif %}
 DEC LR14 1 ; BNE LR14 CR1 batch ;;
 HALT ;;
