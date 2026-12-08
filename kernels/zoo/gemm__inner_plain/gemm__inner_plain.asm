 SET LR0 CR0 ; SET LR7 {{ cr.minusone }} ; SET LR8 CR0 ;;
 SET LR9 {{ cr.rows }} ; INC LR11 128 ;;
row:
 SET LR4 {{ cr.n }} ; SET LR10 CR0 ; SET LR1 CR0 ;;
 INC LR10 2 ; LD.MULT R0 LR0 {{ cr.w }} ;;
 LD.MULT.CYCLIC LR0 {{ cr.w }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
channel:
 SET LR2 LR8 ; SET LR3 LR10 ; SET LR12 CR1 ;;
 DEC LR2 1 ; LD.MULT R0 LR3 {{ cr.w }} ;;
 LD.MULT.CYCLIC LR12 {{ cr.w }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ;;
 SET LR6 {{ cr.width }} ;;
dot:
 LD.MULT R0 LR3 {{ cr.w }} ; INC LR3 1 ;;
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR1 {{ cr.full }}.L ; DEC LR6 1 ; BNE LR6 CR1 dot ;;
 INC LR1 1 ; DEC LR4 1 ; SET LR10 LR3 ;;
 INC LR10 1 ; BNE LR1 LR11 no_store ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; SET LR1 CR0 ; LD.MULT R0 LR0 {{ cr.w }} ;;
 LD.MULT.CYCLIC LR0 {{ cr.w }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
no_store:
 BNE LR4 CR0 channel ;;
 {% if n % 128 %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
 {% endif %}
 ADD LR8 LR8 {{ cr.width }} ; DEC LR9 1 ; BNE LR9 CR1 row ;;
 HALT ;;
