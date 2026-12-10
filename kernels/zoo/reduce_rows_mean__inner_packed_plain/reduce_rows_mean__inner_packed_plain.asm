{# Each packed spatial row belongs to one channel. #}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
channel:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR4 CR0 ;;
 BLT.S LR4 {{ cr.rowcountm1 }} first ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.lastds }}.L ; INC LR2 1 ;;
 BEQ LR0 CR0 store ;;
first:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.fullds }}.L ; INC LR2 1 ; INC LR4 1 ;;
 BLT.S LR4 {{ cr.rowcountm1 }} more ;;
 BEQ LR0 CR0 last ;;
more:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.fullds }}.L ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.rowcountm2 }} more ;;
last:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.lastds }}.L ; INC LR2 1 ;;
store:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
 INC LR3 1 ; BLT.S LR3 {{ cr.rowsm1 }} channel ;;
 HALT ;;
