SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
outer_loop:
SET LR2 CR0 ;;
row_loop:
LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
LD.MULT R0 LR0 {{ cr.in0 }} ;;
MULT.RC.VV LR3 R0 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
INC LR2 1 ;;
BEQ LR2 {{ cr.width }} last_row ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
INC LR0 1 ;;
BEQ CR0 CR0 row_loop ;;
last_row:
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR0 ;;
INC LR0 1 ; INC LR1 1 ;;
BLT.S LR1 {{ cr.outer }} outer_loop ;;
HALT ;;
