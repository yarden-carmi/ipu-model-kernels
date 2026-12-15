{% set chunks = (n + 127) // 128 %}
 SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
 SET LR7 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
 DEC LR7 1 ;;
channel:
{% if chunks <= 32 %}
{% for i in range(chunks - 1) %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if i == 0 %}.FIRST{% endif %} LR7 {{ cr.valid }}.L ; INC LR2 1 {% if i == 0 %}; INC LR7 1{% endif %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endfor %}
{% else %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.valid }}.L ; INC LR2 1 ; INC LR7 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR5 CR0 ;;
chunk:
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.valid }}.L ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR5 1 ; BLT.S LR5 {{ cr.chunk_loop }} chunk ;;
{% endif %}
 MULT.RC.VE LR0 {{ cr.inv }} 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if chunks == 1 %}.FIRST{% endif %} LR7 {{ cr.tail }}.L ; ADD LR2 LR2 {{ cr.skip }} ; INC LR6 1 {% if chunks == 1 %}; INC LR7 1{% endif %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR6 {{ cr.rowsm1 }} more ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.lastv }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; HALT ;;
more:
 BLT.S LR7 {{ cr.lanes }} channel ;;
 ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; SET LR7 CR0 ;;
 INC LR8 1 ; DEC LR7 1 ; BEQ LR0 CR0 channel ;;
