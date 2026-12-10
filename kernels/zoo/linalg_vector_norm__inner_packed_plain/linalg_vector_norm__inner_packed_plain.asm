SET LR1 CR0 ;;
{% for i in range(5) %}
LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR1 ;;
INC LR1 1 ;;
{% endfor %}
SET LR0 CR0 ;;
row:
SET LR2 LR0 ;;
SET LR3 CR0 ;;
LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ;;
MULT.RC.VS LR3 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
ADD LR2 LR2 {{ cr.step }} ;;
SET LR4 CR1 ;;
channel:
LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR3 ;;
MULT.RC.VS LR3 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
ADD LR2 LR2 {{ cr.step }} ; INC LR4 1 ;;
BLT.S LR4 {{ cr.in0_d1 }} channel ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.scratch_qf }}.L {{ cr.tmp }} LR0 ;;
INC LR0 1 ;;
BLT.S LR0 {{ cr.total }} row ;;
SET LR1 CR0 ;;
{% for i in range(5) %}
LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR1 ;;
INC LR1 1 ;;
{% endfor %}
SET LR0 CR0 ;;
write:
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ;;
MULT.RC.VE LR3 CR1 0 LR3 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
INC LR0 1 ;;
BLT.S LR0 {{ cr.total }} write ;;
HALT ;;
