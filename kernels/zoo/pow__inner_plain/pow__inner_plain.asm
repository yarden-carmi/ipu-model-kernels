 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
 SET LR4 CR0 ;;
block:
 LD.MULT.CYCLIC LR1 CR2 LR0 ;;
 LD.MULT R0 LR1 CR2 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
 {% if out0_d1 % 128 %}
 BEQ LR4 {{ cr.blocks }} tail ;;
 {% endif %}
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
 BNE LR4 {{ cr.blocks }} block ;;
 {% if out0_d1 % 128 %}
 BEQ CR0 CR0 nextrow ;;
tail:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
 INC LR1 1 ;;
nextrow:
 {% endif %}
 INC LR2 1 ;;
 BLT.S LR2 {{ cr.in0_d0 }} row ;;
 HALT ;;
