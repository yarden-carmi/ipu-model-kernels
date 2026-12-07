 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
 SET LR5 CR0 ; SET LR6 CR0 ;;
channel:
 SET LR4 CR0 ;;
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 BEQ LR4 {{ cr.spatialm1 }} store ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR4 CR1 ;;
 BEQ LR4 {{ cr.spatialm1 }} last ;;
spatial:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.spatialm2 }} spatial ;;
last:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR5 {{ cr.spatialds }}.L ;;
 BEQ CR0 CR0 advance ;;
store:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.spatialds }}.L ;;
advance:
 INC LR1 1 ;;
 INC LR3 1 ; INC LR5 1 ;;
 BEQ LR3 {{ cr.totalm1 }} final ;;
 BLT.S LR5 {{ cr.lanes }} channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 INC LR6 1 ; SET LR5 CR0 ;;
 BEQ CR0 CR0 channel ;;
final:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastv }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 HALT ;;
