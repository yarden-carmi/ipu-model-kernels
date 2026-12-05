 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR5 CR0 ;;
 BEQ {{ cr.spatialm1 }} {{ cr.six }} fast_channel ;;
channel:
 SET LR1 LR3 ; SET LR4 CR0 ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 BEQ CR0 {{ cr.spatialm1 }} single ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.spatialds }}.L ; ADD LR1 LR1 {{ cr.total }} ; SET LR4 CR1 ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 BEQ LR4 {{ cr.spatialm1 }} last_spatial ;;
spatial:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.spatialds }}.L ; ADD LR1 LR1 {{ cr.total }} ; INC LR4 1 ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.spatialm1 }} spatial ;;
last_spatial:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.spatialds }}.L ; BEQ CR0 CR0 finish ;;
single:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.spatialds }}.L ;;
finish:
 INC LR2 1 ; INC LR3 1 ; BEQ LR3 {{ cr.totalm1 }} last ;;
 BLT.S LR2 {{ cr.lanes }} channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 SET LR2 CR0 ; INC LR5 1 ; BEQ CR0 CR0 channel ;;
last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastv }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 HALT ;;
{% macro step(first) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; {{ 'AGG.SUM.FIRST' if first else 'AGG.SUM' }} LR2 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.total }} ;;
{% endmacro %}
fast_channel:
 SET LR1 LR3 ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for i in range(6) %}{{ step(i == 0) }}{% endfor %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.spatialds }}.L ;;
 INC LR2 1 ; INC LR3 1 ; BEQ LR3 {{ cr.totalm1 }} last ;;
 BLT.S LR2 {{ cr.lanes }} fast_channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 SET LR2 CR0 ; INC LR5 1 ; BEQ CR0 CR0 fast_channel ;;
