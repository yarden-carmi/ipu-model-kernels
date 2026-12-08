SET LR0 CR0 ;;
{% for i in range(5) %}
LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;
INC LR0 1 ;;
{% endfor %}
SET LR2 CR0 ; SET LR9 CR0 ; SET LR0 CR0 ;;
SET LR1 CR1 ;;
site:
SET LR3 CR0 ; SET LR8 CR0 ; SET LR1 CR1 ;;
chunk:
LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
BEQ LR3 CR0 first ;;
SET LR12 LR3 ;;
INC LR12 1 ;;
BEQ LR12 {{ cr.blocks }} last ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.full }}.L ;;
B next ;;
last:
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.tail }}.L ;;
B next ;;
first:
{% if channels <= 128 %}
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.tail }}.L ;;
{% else %}
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.full }}.L ;;
{% endif %}
next:
INC LR2 1 ; INC LR3 1 ;;
BLT.S LR3 {{ cr.blocks }} chunk ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
SET LR5 CR0 ;;
INC LR5 2 ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR5 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
SET LR6 CR0 ;;
INC LR6 3 ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
SET LR7 CR0 ;;
INC LR7 4 ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR7 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR6 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
LD.MULT R0 LR5 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
INC LR9 1 ;;
BLT.S LR9 {{ cr.sites }} site ;;
HALT ;;
