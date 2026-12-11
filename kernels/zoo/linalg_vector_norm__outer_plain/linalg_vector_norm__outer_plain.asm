{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
SET LR11 CR0 ;;
row:
SET LR2 CR0 ; SET LR9 CR0 ; SET LR12 CR1 ;;
INC LR12 1 ;;
slot:
SET LR1 LR8 ; SET LR10 CR0 ;;
height:
SET LR3 {{ cr.chunks }} ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if channels <= 128 %}
MULT.RC.VS LR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.tail }}.L ; INC LR1 1 ; DEC LR3 1 ;;
{% else %}
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.full }}.L ; INC LR1 1 ; DEC LR3 1 ;;
{% endif %}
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
MULT.RC.VS LR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.tail }}.L ;;
{% endif %}
sum_done:
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
SET LR4 CR1 ; ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR4 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR12 ;;
INC LR12 1 ;;
INC LR2 1 ; INC LR10 1 ; ADD LR8 LR8 {{ cr.step }} ;;
SET LR1 LR8 ;;
BLT.S LR10 {{ cr.in0_d2 }} height ;;
ADD LR8 LR11 {{ cr.chunks }} ; INC LR9 1 ;;
SET LR11 LR8 ;;
BLT.S LR9 {{ cr.pack }} slot ;;
SET LR2 CR0 ; SET LR12 CR1 ;;
INC LR12 1 ;;
gather:
LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR0 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ;;
INC LR12 1 ; INC LR2 1 ;;
BLT.S LR2 LR14 gather ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
INC LR7 1 ;;
BLT.S LR7 {{ cr.rows }} row ;;
HALT ;;
