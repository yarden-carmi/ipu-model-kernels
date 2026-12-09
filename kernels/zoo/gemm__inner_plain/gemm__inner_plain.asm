 SET LR0 CR0 ; SET LR13 CR0 ; SET LR10 CR0 ;;
 DEC LR13 1 ; SET LR9 {{ cr.channels }} ; DEC LR10 1 ;;
 SET LR4 CR0 ;;
 INC LR4 127 ;;
channel:
 SET LR8 CR0 ; SET LR12 {{ cr.total }} ; SET LR11 CR0 ;;
 SET LR14 {{ cr.in0_d0 }} ; SET LR6 CR0 ;;
 DEC LR6 1 ;;
element:
 SET LR2 LR8 ; SET LR5 {{ cr.chunk_count }} ;;
 DEC LR2 1 ;;
 LD.MULT R0 LR10 {{ cr.w }} ; INC LR10 1 ; INC LR6 1 ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.full }}.L ;;
{% if (k + 127) // 128 <= 32 %}
{% for i in range((k + 127) // 128) %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 LD.MULT R0 LR10 {{ cr.w }} ; INC LR10 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ;;
{% endfor %}
{% else %}
chunk:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 LD.MULT R0 LR10 {{ cr.w }} ; INC LR10 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; DEC LR5 1 ; BNE LR5 CR1 chunk ;;
{% endif %}
 SUB LR10 LR10 {{ cr.chunk_count }} ; DEC LR12 1 ; DEC LR14 1 ;;
 DEC LR10 1 ;;
 BEQ LR14 CR0 next_row ;;
 ADD LR8 LR8 {{ cr.batch_stride }} ; B next_ptr ;;
next_row:
 SUB LR8 LR8 {{ cr.rewind }} ; SET LR14 {{ cr.in0_d0 }} ;;
next_ptr:
 BEQ LR12 CR0 last ;;
 INC LR11 1 ; BLT.S LR6 LR4 element ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; SET LR11 CR0 ; SET LR6 CR0 ;;
 DEC LR6 1 ; B element ;;
last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ;;
 ADD LR10 LR10 {{ cr.chunk_count }} ; DEC LR9 1 ;;
 INC LR10 1 ; BNE LR9 CR0 channel ;;
 HALT ;;
