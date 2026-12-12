{% set k = (s1_channels + 127) // 128 %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set q = cr.scratch_qf ~ '.H' %}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %}{% if loop.last %} SET LR4 CR0 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
INC LR3 128 ; INC LR4 1 ;;
row_loop:
{% for i in range(k) %}
SET LR5 LR2 ; SET LR7 CR0 ;;
{% if i %}INC LR5 {{ i }} ; INC LR7 {{ i }} ;;{% endif %}
LD.MULT R0 LR5 {{ cr.in0 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR7 {{ cr.bias }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_bias }}.L ; ACC.ADD ; INC LR7 {{ k }} ; LD.MULT R0 LR7 {{ cr.bias }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_bias }}.L ; ACC.ADD ; SET LR5 CR0 ;;
INC LR5 {{ 8 + i }} ; ACTIVATE.QUANTIZE identity {{ tail if loop.last else full }} {{ q }} {{ cr.tmp }} LR5 ;;
{% endfor %}
SET LR5 CR0 ; MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{% for i in range(k) %}
{% if loop.first %}INC LR5 8 ;{% endif %} LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR3 ;;
MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ q }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1{% endif %} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
INC LR8 3 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
DEC LR8 2 ; LD.MULT R0 LR12 CR0 ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR8 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR12 CR0 ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ; SET LR5 LR2 ; SET LR7 CR0 ;;
{% for i in range(k) %}
INC LR8 {{ 3 if loop.first else 9 - k }}{% if not loop.first %} ; INC LR5 1{% endif %} ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_weight }}.L {{ cr.tmp }} LR4 ;;
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR7 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; SET LR8 LR7 ;;
INC LR8 {{ k }} ; LD.MULT R0 LR8 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD ; INC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
{% endfor %}
INC LR5 1 ;; SET LR2 LR5 ;;
BLT.S LR2 {{ lr.M }} row_loop ;;
HALT ;;
