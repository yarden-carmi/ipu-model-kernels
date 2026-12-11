{% macro finish(ds) %}
ACTIVATE.QUANTIZE identity {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
SET LR4 CR1 ;;
ACTIVATE.QUANTIZE rsqrt {{ ds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR4 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endmacro %}
{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR8 CR0 ; SET LR9 CR0 ;;
row:
SET LR7 CR0 ;;
chunk:
SET LR3 LR1 ; SET LR4 CR0 ;;
LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
ADD LR3 LR3 {{ cr.width_chunks }} ; INC LR4 1 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
BEQ LR4 {{ cr.channels }} sum_done ;;
channel:
LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
ADD LR3 LR3 {{ cr.width_chunks }} ; INC LR4 1 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
BLT.S LR4 {{ cr.channels }} channel ;;
sum_done:
{% if out0_d3 > 128 and out0_d3 % 128 %}
SET LR5 LR7 ;;
INC LR5 1 ;;
BEQ LR5 {{ cr.width_chunks }} last ;;
{{ finish(cr.full) }}
B stored ;;
last:
{{ finish(cr.tail) }}
stored:
{% elif out0_d3 % 128 %}
{{ finish(cr.tail) }}
{% else %}
{{ finish(cr.full) }}
{% endif %}
INC LR1 1 ; INC LR2 1 ; INC LR7 1 ;;
BLT.S LR7 {{ cr.width_chunks }} chunk ;;
ADD LR9 LR9 {{ cr.row_step }} ; INC LR8 1 ;;
SET LR1 LR9 ;;
BLT.S LR8 {{ cr.rows }} row ;;
HALT ;;
