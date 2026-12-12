{% set k = (s2_channels + 127) // 128 %}
{% set q = cr.scratch_qf ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR3 CR0 ; SET LR8 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR2 ;;
INC LR3 128 ; DEC LR8 1 ; SET LR9 CR0 ;;
INC LR9 128 ;;
INC LR9 128 ;;
ADD LR7 LR9 LR3 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR9 ;;
row:
{% for i in range(k) %}
LD.MULT R0 LR1 {{ cr.in0 }} ;;
MULT.RC.VV LR2 R0 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 CR0 ;;
{% if i %}INC LR4 {{ i }} ;;{% endif %}
ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.tmp }} LR4 ; INC LR1 1 ;;
{% endfor %}
{% for i in range(k) %}
SET LR4 CR0 ;;
{% if i %}INC LR4 {{ i }} ;;{% endif %}
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }} ;;
{% endfor %}
SET LR4 CR0 ;;
INC LR4 {{ k }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ; SET LR5 CR1 ;;
MULT.RC.VE LR9 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.scale }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR4 1 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
{% for i in range(k) %}
SET LR4 CR0 ;;
{% if i %}INC LR4 {{ i }} ;;{% endif %}
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; SET LR5 CR0 ;;
INC LR5 {{ k + 2 }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_weight }}.L {{ cr.tmp }} LR5 ;;
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR7 ;;
LD.MULT R0 LR4 {{ cr.weight }} ;;
MULT.RC.VV LR7 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ;;
{% endfor %}
BLT.S LR1 {{ cr.count }} row ;;
HALT ;;
