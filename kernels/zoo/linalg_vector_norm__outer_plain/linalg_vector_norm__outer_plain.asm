{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
SET LR5 CR0 ;;
site:
SET LR3 {{ cr.chunks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {% if channels <= 128 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {% if channels <= 128 %}{{ cr.tail }}{% else %}{{ cr.full }}{% endif %}.L ; INC LR1 1 ; DEC LR3 1 ;;
BEQ LR3 CR0 sum_done ;;
chunk:
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if channels % 128 %}
BEQ LR3 CR1 last_chunk ;;
{% endif %}
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR1 1 ; DEC LR3 1 ;;
BNE LR3 CR0 chunk ;;
{% if channels % 128 %}
last_chunk:
MULT.RC.VS LR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.tail }}.L ; INC LR1 1 ;;
{% endif %}
sum_done:
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
SET LR4 CR1 ; ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR4 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.results }} LR5 ;;
INC LR5 1 ;;
BLT.S LR5 {{ cr.width }} site ;;
SET LR5 CR0 ;;
gather:
LD.MULT.CYCLIC LR5 {{ cr.results }} LR0 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ;;
INC LR5 1 ;;
BLT.S LR5 {{ cr.width }} gather ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
INC LR2 1 ;;
BLT.S LR2 {{ cr.rows }} row ;;
HALT ;;
