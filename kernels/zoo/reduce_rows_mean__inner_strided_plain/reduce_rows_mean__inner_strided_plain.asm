{# Contiguous reduction lanes; gather each row's result directly into the output lane. #}
{% if n <= 128 and out0_d2 <= 128 %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 SET LR8 CR0 ;;
fast_channel:
 SET LR2 LR5 ; SET LR6 CR0 ;;
 {% if out0_d2 > 1 %} DEC LR6 1 ;; {% endif %}
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 {% if out0_d2 > 1 %}
fast_row:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.tail }}.L ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.rowstep }} ; INC LR6 1 ; BLT.S LR6 {{ lr.loopbound }} fast_row ;;
 {% endif %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.tail }}.L {% if out0_d2 > 1 %}; INC LR6 1 {% endif %};;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR5 LR5 {{ lr.chunks }} ;;
 INC LR3 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.channelsm1 }} fast_channel ;;
 HALT ;;
{% else %}
 SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
 SET LR8 CR0 ;;
channel:
 SET LR2 LR5 ; SET LR6 CR0 ; SET LR7 CR0 ;;
row:
 LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR4 CR0 ;;
 {% if n > 128 %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 {% if n > 256 %}
chunk:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR4 1 ; BLT.S LR4 {{ cr.chunkm2 }} chunk ;;
 {% endif %}
 {% endif %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if n <= 128 %}.FIRST{% endif %} LR6 {{ cr.tail }}.L ; INC LR7 1 ;;
 {% if n > 128 %} SUB LR2 LR2 {{ cr.chunkm2 }} ; DEC LR2 1 ;; {% endif %}
 ADD LR2 LR2 {{ cr.rowstep }} ; INC LR6 1 ;;
 BEQ LR7 {{ cr.out0_d2 }} channel_end ;;
 BLT.S LR6 {{ lr.limit }} row ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR6 CR0 ;;
 INC LR3 1 ; B row ;;
channel_end:
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; ADD LR5 LR5 {{ lr.chunks }} ;;
 INC LR3 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.channelsm1 }} channel ;;
 HALT ;;
{% endif %}
