{% set chunks = (n + 127) // 128 %}
{% set pitch = (in0_d2 + 127) // 128 %}
SET LR2 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
SET LR6 CR0 ; SET LR7 CR0 ;;
INC LR7 127 ; DEC LR3 1 ;;
LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
row:
{% if chunks > 32 %}
SET LR4 CR1 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR3 {{ cr.valid }}.L ; INC LR2 1 ; INC LR3 1 ; INC LR6 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
chunk_loop:
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.valid }}.L ; INC LR2 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.chunk_last }} chunk_loop ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR3 {{ cr.tail }}.L ; ADD LR2 LR2 {{ cr.pitch_step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; BLT.S LR3 LR7 partial ;;
{% else %}
{% for i in range(chunks) %}
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{% if i == 0 %}.FIRST{% endif %} LR3 {{ cr.tail if i == chunks - 1 else cr.valid }}.L ; {% if i == chunks - 1 %}ADD LR2 LR2 {{ cr.pitch_step }}{% else %}INC LR2 1{% endif %} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 {% if i == 0 %}; INC LR3 1 ; INC LR6 1{% endif %}{% if i == chunks - 1 %}; BLT.S LR3 LR7 partial{% endif %} ;;
{% endfor %}
{% endif %}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR3 CR0 ;;
INC LR5 1 ; DEC LR3 1 ;;
BLT.S LR6 {{ cr.rows }} row ;;
HALT ;;
partial:
BLT.S LR6 {{ cr.rows }} row ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
HALT ;;
