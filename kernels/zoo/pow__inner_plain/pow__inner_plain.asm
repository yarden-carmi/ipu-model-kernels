 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
outer:
 SET LR2 CR0 ;;
inner:
 LD.MULT R0 LR0 {{ cr.in0 }} ;;
 LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR1 ;;
 MULT.RC.VV LR1 R0 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
 INC LR2 1 ;;
 {% if in0_d1 % 128 %}
 BEQ LR2 {{ cr.width }} last ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ; B stored ;;
 {% if in0_d1 % 128 %}
last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
 {% endif %}
stored:
 INC LR0 1 ; BLT.S LR2 {{ cr.width }} inner ;;
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.in0_d0 }} outer ;;
 HALT ;;
