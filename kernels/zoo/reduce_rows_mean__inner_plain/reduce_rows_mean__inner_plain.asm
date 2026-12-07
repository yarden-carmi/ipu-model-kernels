 SET LR0 CR0 ; SET LR3 CR0 ;;
channel:
 SET LR1 LR3 ; SET LR4 CR0 ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 BEQ LR4 {{ cr.spatialm1 }} single ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.total }} ; INC LR4 1 ;;
 BEQ LR4 {{ cr.spatialm1 }} last ;;
spatial:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ADD LR1 LR1 {{ cr.total }} ; INC LR4 1 ; BLT.S LR4 {{ cr.spatialm2 }} spatial ;;
last:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.spatialds }}.L ;;
 BEQ CR0 CR0 store ;;
single:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.spatialds }}.L ;;
store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
 INC LR3 1 ; BLT.S LR3 {{ cr.totalm1 }} channel ;;
 HALT ;;
