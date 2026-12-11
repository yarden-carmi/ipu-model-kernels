{% set chunks = (n + 127) // 128 %}
{% set pitch = (in0_d2 + 127) // 128 %}
SET LR2 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
SET LR6 CR0 ; SET LR7 CR0 ;;
INC LR7 128 ;;
LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
row:
{% for i in range(chunks) %}
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{% if i == 0 %}.FIRST{% endif %} LR3 {{ cr.tail if i == chunks - 1 else cr.valid }}.L ; INC LR2 {{ pitch - chunks + 1 if i == chunks - 1 else 1 }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
{% endfor %}
INC LR3 1 ; INC LR6 1 ;;
BLT.S LR3 LR7 partial ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; SET LR3 CR0 ;;
INC LR5 1 ;;
BLT.S LR6 {{ cr.rows }} row ;;
HALT ;;
partial:
BLT.S LR6 {{ cr.rows }} row ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
HALT ;;
