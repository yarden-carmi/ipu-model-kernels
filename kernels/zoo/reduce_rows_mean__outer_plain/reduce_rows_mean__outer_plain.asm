 SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
 SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
 {% if in0_d3 > 1 %}
 LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
 {% endif %}
channel:
 SET LR4 CR0 ; SET LR5 LR1 ;;
 {% if in0_d3 == 1 %}
 LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
 {% endif %}
 BEQ {{ cr.spatialm1 }} {{ cr.six }} spatial7 ;;
 BEQ LR4 {{ cr.spatialm1 }} store ;;
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.in0_d1 }} ; SET LR4 CR1 ;;
 BEQ LR4 {{ cr.spatialm1 }} last ;;
spatial:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.in0_d1 }} ; INC LR4 1 ; BLT.S LR4 {{ cr.spatialm2 }} spatial ;;
last:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.spatialds }}.L {% if in0_d3 > 1 %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
 BEQ CR0 CR0 advance ;;
spatial7:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.in0_d1 }} ;;
 {% for i in range(5) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.spatialds }}.L ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR5 LR5 {{ cr.in0_d1 }} ;;
 {% endfor %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.spatialds }}.L {% if in0_d3 > 1 %}; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0{% endif %} ;;
 BEQ CR0 CR0 advance ;;
store:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.spatialds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.spatialds }}.L ;;
advance:
 {% if in0_d3 == 1 %} INC LR1 1 ; {% endif %} INC LR3 1 ; INC LR7 1 ;;
 BEQ LR3 {{ cr.totalm1 }} final ;;
 BLT.S LR7 {{ cr.lanes }} channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; SET LR7 CR0 ;;
 INC LR6 1 ;;
 BEQ CR0 CR0 channel ;;
final:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastv }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
 HALT ;;
