{% set full = cr.sizes ~ '.H' %}
{% set tail = cr.sizes ~ '.L' %}
row:
SET LR2 CR0 ;;
chunk:
LD.MULT R0 LR1 {{ cr.in0 }} ;;
INC LR2 1 ;;
BEQ LR2 {{ cr.chunks }} last ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
INC LR1 1 ;;
BLT.S LR2 {{ cr.chunks }} chunk ;;
last:
MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
INC LR1 1 ;;
BLT.S LR1 {{ cr.rows }} row ;;
HALT ;;
