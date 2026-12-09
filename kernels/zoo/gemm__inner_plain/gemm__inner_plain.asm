 SET LR0 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 DEC LR6 1 ; SET LR14 {{ cr.channels }} ;;
channel:
 SET LR8 CR0 ; SET LR11 LR12 ;;
batch:
 SET LR2 LR8 ; SET LR13 {{ cr.width }} ; SET LR5 CR0 ;;
element:
 SET LR3 LR7 ; SET LR4 LR2 ;;
 DEC LR3 1 ; DEC LR4 1 ;;
 LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; INC LR3 1 ;;
 LD.MULT R0 LR10 {{ cr.w }} ; SET LR15 {{ cr.inchunks }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
{% if (k + 127) // 128 <= 32 %}
{% for i in range((k + 127) // 128) %}
 LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1{% endif %} ;;
{% endfor %}
{% else %}
dot:
 LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; DEC LR15 1 ; BEQ LR15 CR1 dot_end ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
 B dot ;;
dot_end:
{% endif %}
 INC LR5 1 ; ADD LR2 LR2 LR1 ; DEC LR13 1 ; BEQ LR5 {{ cr.lanes }} store_full ;;
next:
 BNE LR13 CR0 element ;;
 BEQ LR5 CR0 batch_end ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
batch_end:
 SET LR8 LR2 ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
 ADD LR7 LR7 {{ cr.wstride }} ; DEC LR14 1 ; BNE LR14 CR1 channel ;;
 HALT ;;
store_full:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; SET LR5 CR0 ; B next ;;
