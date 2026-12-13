{% set iq = cr.qf_in0 ~ '.L' %}
{% set q = cr.scratch_qf ~ '.H' %}
{% set s = cr.scratch_qf ~ '.L' %}
{% set full = cr.tail ~ '.H' %}
{% set tail = cr.tail ~ '.L' %}
{% set k = (channels + 127) // 128 %}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
INC LR3 128 ; SET LR4 CR0 ;;
SET LR10 CR0 ; INC LR4 1 ;;
row_loop:
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; SET LR5 LR10 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR3 ;;
{% for i in range(k) %}
MULT.RC.VS LR3 0 LR0 {{ tail if loop.last else full }} {{ iq }} ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ tail if loop.last else full }}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR3{% endif %} ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; SET LR6 CR0 ;;
INC LR6 6 ; ACTIVATE.QUANTIZE identity {{ full }} {{ s }} {{ cr.tmp }} LR6 ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.final_scale }} 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE relu6 {{ full }} {{ s }} {{ cr.tmp }} LR6 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ s }} ; ACC.ADD ; SET LR8 CR0 ; ACTIVATE.QUANTIZE rsqrt {{ full }} {{ s }} {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ s }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; ADD LR9 LR3 LR3 ;;
MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR8 5 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR8 ; SET LR5 LR10 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR9 ; SET LR7 CR0 ;;
{% for i in range(k) %}
MULT.VE LR0 {{ cr.input_scale }} 0 LR0 {{ full }} {{ iq }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; INC LR4 1 ; ACTIVATE.QUANTIZE identity {{ full }} {{ q }} {{ cr.tmp }} LR4 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
{% for j in range(2) %}
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; DEC LR4 1 ; LD.MULT R0 LR4 {{ cr.tmp }}{% endif %} ;;
{% endfor %}
{% for j in range(2) %}
MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
MULT.RC.VV LR9 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.last %} ; ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_weight }}.L {{ cr.tmp }} LR4 ; SET LR8 LR7 ; LD.MULT R0 LR7 {{ cr.weight }}{% endif %} ;;
{% endfor %}
LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ; INC LR8 {{ k }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR8 {{ cr.weight }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ full }} {{ cr.qf_weight }}.L ; ACC.ADD ; INC LR7 1 ; SET LR8 LR2 ;;
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail if loop.last else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR5 1 ; INC LR2 1{% if not loop.last %} ; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
INC LR10 {{ in0_d2 * ((in0_d3 + 127) // 128) }} ; SET LR0 CR0 ; BLT.S LR2 {{ lr.M }} row_loop ;;
HALT ;;
