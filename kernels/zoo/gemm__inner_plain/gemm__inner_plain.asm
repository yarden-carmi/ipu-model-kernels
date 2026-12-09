 SET LR0 CR0 ; SET LR13 CR0 ; SET LR8 CR0 ;;
 DEC LR13 1 ; SET LR14 {{ cr.in0_d0 }} ; SET LR4 CR0 ;;
 INC LR4 127 ;;
batch:
 SET LR9 {{ cr.channels }} ; SET LR10 CR0 ; SET LR11 CR0 ;;
 SET LR6 CR0 ; DEC LR10 1 ;;
 DEC LR6 1 ;;
channel:
 SET LR2 LR8 ; SET LR12 {{ cr.rowcount }} ;;
 DEC LR2 1 ;;
element:
 SET LR5 {{ cr.chunk_count }} ; LD.MULT R0 LR10 {{ cr.w }} ; INC LR10 1 ; INC LR6 1 ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.full }}.L ;;
{% if (k + 127) // 128 <= 32 %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
{% for i in range((k + 127) // 128) %}
 LD.MULT R0 LR10 {{ cr.w }} ; INC LR10 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1{% endif %} ;;
{% endfor %}
{% else %}
chunk:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 LD.MULT R0 LR10 {{ cr.w }} ; INC LR10 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.full }}.L ; DEC LR5 1 ; BNE LR5 CR1 chunk ;;
{% endif %}
 SUB LR10 LR10 {{ cr.chunk_count }} ; DEC LR12 1 ;;
 DEC LR10 1 ;;
 BLT.S LR6 LR4 not_full ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; SET LR6 CR0 ;;
 DEC LR6 1 ;;
not_full:
 BNE LR12 CR0 element ;;
 ADD LR10 LR10 {{ cr.chunk_count }} ; DEC LR9 1 ; INC LR11 1 ;;
 INC LR10 1 ;;
 BEQ LR11 CR1 maybe_last ;;
 SET LR11 CR0 ;;
{% if (2 * out0_d1) % 128 != 0 %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.pair_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ; SET LR6 CR0 ;;
 DEC LR6 1 ;;
{% endif %}
 BNE LR9 CR0 channel ;;
 B batch_end ;;
maybe_last:
 BNE LR9 CR0 channel ;;
{% if out0_d1 % 128 != 0 %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.single_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; INC LR13 1 ;;
{% endif %}
batch_end:
 ADD LR8 LR8 {{ cr.batch_stride }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
 HALT ;;
