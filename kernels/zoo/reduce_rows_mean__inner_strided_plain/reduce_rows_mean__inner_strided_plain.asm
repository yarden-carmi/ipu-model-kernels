{# Each logical row is contiguous in the lane dimension. #}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
 SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 {% if n <= 128 %} SET LR4 {{ cr.heightm1 }} ;; {% endif %}
row:
 {% if n > 128 %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR4 CR0 ;;
 {% if n > 256 %}
chunk:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR4 1 ; BLT.S LR4 {{ cr.chunkm2 }} chunk ;;
 {% endif %}
 {% endif %}
 {% if n <= 128 %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.tail }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR7 LR3 ; INC LR3 1 ; ADD LR2 LR2 {{ cr.rowstep }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR3 LR4 row ;;
 INC LR5 1 ; ADD LR4 LR4 {{ cr.height }} ;;
 SET LR2 LR5 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.rowsm1 }} row ;;
 HALT ;;
 {% else %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.tail }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR7 LR3 ; INC LR3 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.heightm1 }} next ;;
 INC LR5 1 ; SET LR6 CR0 ;;
 SET LR2 LR5 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.rowsm1 }} row ;;
 HALT ;;
 {% endif %}
next:
 {% if n > 128 %}
 ADD LR2 LR2 {{ cr.rowstep }} ; SUB LR2 LR2 {{ cr.chunkm2 }} ; DEC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.rowsm1 }} row ;;
 {% else %}
 ADD LR2 LR2 {{ cr.rowstep }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.rowsm1 }} row ;;
 {% endif %}
 HALT ;;
