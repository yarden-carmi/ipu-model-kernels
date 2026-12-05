 SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
 SET LR3 CR0 ; SET LR5 CR0 ;;
 BEQ {{ cr.spatialm1 }} {{ cr.six }} fast_channel ;;
channel:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; BEQ CR0 {{ cr.spatialm1 }} single ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR4 CR1 ;;
 BEQ LR4 {{ cr.spatialm1 }} last_spatial ;;
spatial:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.spatialm2 }} spatial ;;
last_spatial:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.spatialds }}.L ; INC LR1 1 ; BEQ CR0 CR0 finish_channel ;;
single:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.spatialds }}.L ; INC LR1 1 ;;
finish_channel:
 INC LR2 1 ; INC LR3 1 ; BEQ LR3 {{ cr.total }} last ;;
 BLT.S LR2 {{ cr.lanes }} channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 SET LR2 CR0 ; INC LR5 1 ; BEQ CR0 CR0 channel ;;
last:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastv }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 HALT ;;
{% macro fast_step(first) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; {{ 'AGG.SUM.FIRST' if first else 'AGG.SUM' }} LR2 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
{% endmacro %}
fast_channel:
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for i in range(6) %}{{ fast_step(i == 0) }}{% endfor %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.spatialds }}.L ; INC LR1 1 ;;
 INC LR2 1 ; INC LR3 1 ; BEQ LR3 {{ cr.total }} last ;;
 BLT.S LR2 {{ cr.lanes }} fast_channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
 SET LR2 CR0 ; INC LR5 1 ; BEQ CR0 CR0 fast_channel ;;
