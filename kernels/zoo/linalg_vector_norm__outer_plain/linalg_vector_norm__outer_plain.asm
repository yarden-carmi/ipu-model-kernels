{% macro load_lut(table) %}
SET LR6 CR0 ;;
LD.LUT 0 {{ table }} LR6 ;;
{% for i in range(1, 5) %}
LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR4 CR0 ;;
site:
SET LR3 CR0 ;;
chunk:
LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
INC LR3 1 ; INC LR2 1 ;;
BEQ LR3 LR8 last ;;
BEQ LR3 CR1 first ;;
MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 CR15.L ;;
B chunk ;;
first:
MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 CR15.L ;;
B chunk ;;
last:
BEQ LR3 CR1 only ;;
MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.tail }}.L ;;
B finish ;;
only:
MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.tail }}.L ;;
finish:
{{ load_lut(cr.lut_rsqrt) }}
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.wide }}.H {{ cr.tmp }} LR0 ;;
SET LR1 CR0 ;;
INC LR1 1 ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.wide }}.H {{ cr.tmp }} LR1 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.SUB ;;
SET LR10 CR0 ;;
INC LR10 2 ;;
ACTIVATE.QUANTIZE identity CR15.L {{ cr.wide }}.H {{ cr.tmp }} LR10 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD.FIRST ;;
SET LR11 CR0 ;;
INC LR11 3 ;;
ACTIVATE.QUANTIZE identity CR15.L {{ cr.wide }}.H {{ cr.tmp }} LR11 ;;
LD.MULT R0 LR11 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.SUB ;;
SET LR12 CR0 ;;
INC LR12 4 ;;
ACTIVATE.QUANTIZE identity CR15.L {{ cr.wide }}.H {{ cr.tmp }} LR12 ;;
LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD.FIRST ;;
LD.MULT R0 LR10 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD ;;
LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity CR15.L {{ cr.wide }}.H {{ cr.tmp }} LR11 ;;
LD.MULT R0 LR11 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity CR15.L {{ cr.wide }}.H {{ cr.tmp }} LR12 ;;
LD.MULT R0 LR11 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD.FIRST ;;
LD.MULT R0 LR12 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity CR15.L {{ cr.wide }}.H {{ cr.tmp }} LR11 ;;
LD.MULT R0 LR11 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity CR15.L {{ cr.wide }}.H {{ cr.tmp }} LR12 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD.FIRST ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD ;;
LD.MULT R0 LR11 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.SUB ;;
LD.MULT R0 LR12 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity CR15.L {{ cr.wide }}.H {{ cr.tmp }} LR1 ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.SUB ;;
ACTIVATE.QUANTIZE identity CR15.L {{ cr.wide }}.H {{ cr.tmp }} LR11 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD.FIRST ;;
LD.MULT R0 LR10 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD ;;
LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD ;;
LD.MULT R0 LR10 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
INC LR4 1 ;;
BLT.S LR4 LR9 site ;;
HALT ;;
