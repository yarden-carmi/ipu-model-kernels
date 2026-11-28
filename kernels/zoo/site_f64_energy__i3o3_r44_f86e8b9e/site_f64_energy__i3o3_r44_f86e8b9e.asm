SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
row:
SET LR3 CR0 ;;
chunk:
ADD LR4 LR1 LR3 ; SET LR5 {{ cr.channels }} ;;
LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
LD.MULT R0 LR4 {{ cr.in0 }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR4 {{ cr.chunks }} ; DEC LR5 1 ;;
BEQ LR5 CR0 finish ;;
channel:
LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
LD.MULT R0 LR4 {{ cr.in0 }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR4 {{ cr.chunks }} ; DEC LR5 1 ;;
BNE LR5 CR0 channel ;;
finish:
INC LR3 1 ;;
BEQ LR3 {{ cr.chunks }} finish_tail ;;
ACTIVATE.QUANTIZE rsqrt CR15.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE reciprocal CR15.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
BEQ CR0 CR0 stored ;;
finish_tail:
ACTIVATE.QUANTIZE rsqrt {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE reciprocal {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
stored:
INC LR2 1 ;;
BLT.S LR3 {{ cr.chunks }} chunk ;;
ADD LR1 LR1 {{ cr.row_stride }} ;;
BLT.S LR2 {{ cr.rows }} row ;;
HALT ;;
