{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
INC LR1 1 ;;
site_loop:
SET LR3 CR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
MULT.RC.VS LR3 0 LR3 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR3 {{ cr.full }}.L ; INC LR0 1 ;;
{% for i in range(1, (channels + 127) // 128) %}
LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
MULT.RC.VS LR3 0 LR3 {{ cr.tail if loop.last else cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR3 {{ cr.tail if loop.last else cr.full }}.L ; INC LR0 1 ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR3 ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR1 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR3 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR3 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
INC LR2 1 ;;
BLT.S LR2 {{ cr.sites }} site_loop ;;
HALT ;;
