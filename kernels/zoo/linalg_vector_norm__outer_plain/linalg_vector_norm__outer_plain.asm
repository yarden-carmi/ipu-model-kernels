SET LR0 CR0 ;;
{% for i in range(5) %}
LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;
INC LR0 1 ;;
{% endfor %}
SET LR2 CR0 ; SET LR4 CR0 ; SET LR0 CR0 ;;
SET LR7 CR0 ;;
row:
SET LR5 CR0 ;;
site:
SET LR3 CR0 ;;
chunk:
LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
BEQ LR3 CR0 first ;;
SET LR12 LR3 ;;
INC LR12 1 ;;
BEQ LR12 {{ cr.blocks }} last ;;
MULT.RC.VS LR0 0 LR0 {{ cr.aggfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.aggfull }}.L ;;
B next ;;
last:
MULT.RC.VS LR0 0 LR0 {{ cr.aggfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.tail }}.L ;;
B next ;;
first:
{% if channels <= 128 %}
MULT.RC.VS LR0 0 LR0 {{ cr.aggfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.tail }}.L ;;
{% else %}
MULT.RC.VS LR0 0 LR0 {{ cr.aggfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.aggfull }}.L ;;
{% endif %}
next:
INC LR2 1 ; INC LR3 1 ;;
BLT.S LR3 {{ cr.blocks }} chunk ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.full }}.H {{ cr.tmp }} LR0 ;;
SET LR1 CR0 ;;
INC LR1 1 ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB ;;
SET LR8 CR0 ;;
INC LR8 2 ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ;;
SET LR9 CR0 ;;
INC LR9 3 ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR9 ;;
LD.MULT R0 LR9 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB ;;
SET LR10 CR0 ;;
INC LR10 4 ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR10 ;;
LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ;;
LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR9 ;;
LD.MULT R0 LR9 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR10 ;;
LD.MULT R0 LR9 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ;;
LD.MULT R0 LR10 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR9 ;;
LD.MULT R0 LR9 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR10 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ;;
LD.MULT R0 LR9 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB ;;
LD.MULT R0 LR10 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR1 ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.full }}.H {{ cr.tmp }} LR9 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD.FIRST ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ;;
LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; ACC.ADD ;;
SET LR6 LR5 ;;
INC LR6 8 ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.full }}.H {{ cr.tmp }} LR6 ;;
INC LR5 1 ;;
BLT.S LR5 {{ cr.width }} site ;;
SET LR5 CR0 ;;
pack:
SET LR6 LR5 ;;
INC LR6 8 ;;
LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.full }}.H ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ;;
INC LR5 1 ;;
BLT.S LR5 {{ cr.width }} pack ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
INC LR4 1 ;;
ADD LR7 LR7 {{ cr.width }} ;;
BLT.S LR7 {{ cr.sites }} row ;;
HALT ;;
