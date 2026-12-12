{% for i in range(5) %}
{% if i %}INC LR15 1 ;{% endif %} LD.LUT {{ i }} CR0 LR15 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
row:
SET LR3 LR1 ; SET LR4 {{ cr.in0_d1 }} ;;
LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR4 1 ;;
BEQ LR4 CR0 finish ;;
ADD LR3 LR3 {{ cr.pitch }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; DEC LR4 1 ;;
BEQ LR4 CR0 last ;;
channel:
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR3 LR3 {{ cr.pitch }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; DEC LR4 1 ; BNE LR4 CR1 channel ;;
last:
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
finish:
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.q }}.L {{ cr.tmp }} LR0 ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.valid }}.L {{ cr.q }}.L {{ cr.tmp }} LR2 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR2 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.q }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
INC LR1 1 ;;
BLT.S LR1 {{ cr.total }} row ;;
HALT ;;
