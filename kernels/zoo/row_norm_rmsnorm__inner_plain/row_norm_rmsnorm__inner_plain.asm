{% set iq = cr.qf_in0 ~ '.L' %}
{% set q = cr.qf_weight ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set k = (channels + 127) // 128 %}
LD.LUT 0 CR0 LR6 ; SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
INC LR6 1 ; LD.LUT 1 CR0 LR6 ; INC LR3 128 ; SET LR4 CR0 ;;
INC LR6 1 ; LD.LUT 2 CR0 LR6 ; INC LR4 1 ;;
INC LR6 1 ; LD.LUT 3 CR0 LR6 ;;
INC LR6 1 ; LD.LUT 4 CR0 LR6 ;;
row_loop:
SET LR5 LR2 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ;;
{% for i in range(k) %}
LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR3 ;;
MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1{% endif %} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
LD.MULT R0 LR0 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; SET LR5 LR2 ; SET LR7 CR0 ;;
{% for i in range(k) %}
LD.MULT R0 LR5 {{ cr.in0 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ; SET LR9 LR5 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR7 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ADD LR8 LR7 {{ cr.K }} ;;
LD.MULT R0 LR8 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR7 1 ; INC LR5 1 ;;
{% endfor %}
SET LR2 LR5 ;;
BLT.S LR2 {{ cr.M }} row_loop ;;
HALT ;;
