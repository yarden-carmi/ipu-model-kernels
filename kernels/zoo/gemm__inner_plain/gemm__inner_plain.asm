 SET LR6 CR0 ; SET LR8 {{ cr.minusone }} ; SET LR11 LR12 ;;
 DEC LR6 1 ;;
batch:
 SET LR2 LR8 ; SET LR13 {{ cr.width }} ;;
element:
 SET LR7 {{ cr.minusone }} ; SET LR14 {{ cr.channels }} ; SET LR5 CR0 ;;
channel:
 SET LR3 LR7 ; SET LR4 LR2 ; LD.MULT R0 LR10 {{ cr.w }} ;;
 LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; INC LR3 1 ;;
{% if (k + 127) // 128 > 32 %}
 SET LR15 {{ cr.inchunks }} ;;
{% endif %}
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.full }}.L ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
{% if (k + 127) // 128 <= 32 %}
{% for i in range((k + 127) // 128) %}
 LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1{% else %} ; ADD LR7 LR7 {{ cr.wstride }} ; DEC LR14 1{% endif %} ;;
{% endfor %}
{% else %}
dot:
 LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.full }}.L ; DEC LR15 1 ; BEQ LR15 CR1 dot_end ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
 B dot ;;
dot_end:
 ADD LR7 LR7 {{ cr.wstride }} ; DEC LR14 1 ;;
{% endif %}
 INC LR5 1 ; BEQ LR5 {{ cr.lanes }} store_full ;;
next:
 BNE LR14 CR0 channel ;;
 BEQ LR5 CR0 row_end ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
row_end:
 ADD LR2 LR2 {{ cr.inchunks }} ; DEC LR13 1 ; BNE LR13 CR1 element ;;
 ADD LR8 LR8 LR1 ; DEC LR11 1 ; BNE LR11 CR1 batch ;;
 HALT ;;
store_full:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; SET LR5 CR0 ; B next ;;
