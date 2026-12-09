 SET LR0 CR0 ; SET LR1 CR0 ;;
 {% for i in range(5) %}
 LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR1 ;;
 INC LR1 1 ;;
 {% endfor %}
 SET LR2 CR0 ; SET LR3 CR0 ;;
site:
 SET LR4 CR0 ; SET LR5 LR2 ;;
 LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
 INC LR5 1 ;;
 BEQ LR4 {{ cr.chunks }} last_first ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.full }}.L ;;
next:
 LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR4 1 ;;
 INC LR5 1 ;;
 BEQ LR4 {{ cr.chunks }} last ;;
 MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; B next ;;
last_first:
 MULT.RC.VS LR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.tail }}.L ; B result ;;
last:
 MULT.RC.VS LR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.tail }}.L ;;
result:
 ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ; SET LR1 CR1 ;;
 ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ; SET LR6 CR1 ;;
 INC LR6 1 ;;
 ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
 SET LR7 LR6 ;;
 INC LR7 1 ;;
 ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
 LD.MULT R0 LR7 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; ACC.SUB.FIRST ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
 LD.MULT R0 LR6 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
 ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
 LD.MULT R0 LR0 {{ cr.tmp }} ;;
 LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
 MULT.RC.VV LR0 R0 0 LR0 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
 LD.MULT R0 LR7 {{ cr.tmp }} ;;
 MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR2 LR2 {{ cr.chunks }} ;;
 INC LR3 1 ;;
 BLT.S LR3 {{ cr.total }} site ;;
 HALT ;;
