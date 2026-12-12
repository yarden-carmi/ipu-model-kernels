{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
SET LR3 CR0 ;;
INC LR3 128 ;;
row:
{% for i in range(s2_channels // 128) %}
LD.MULT.CYCLIC LR0 {{ cr.scalar }} LR3 ;; LD.MULT R0 LR1 {{ cr.in0 }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR4 CR0 ;;
INC LR4 {{ 4 + i }} ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR4 ; INC LR1 1 ;;
{% endfor %}
{% for i in range(s2_channels // 128) %}
SET LR4 CR0 ;; INC LR4 {{ 4 + i }} ; LD.MULT.CYCLIC LR4 {{ cr.tmp }} LR3 ;;
MULT.RC.VS LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.full }}.L ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.scratch_qf }}.H {{ cr.tmp }} LR0 ; LD.MULT.CYCLIC LR0 {{ cr.scale }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.H ; ACC.ADD.FIRST ;;
LD.MULT R0 LR0 {{ cr.epsilon }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.H ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.scratch_qf }}.H {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR3 ;;
SET LR4 CR0 ; SET LR5 CR0 ;;
{% for i in range(s2_channels // 128) %}
SET LR4 CR0 ;; INC LR4 {{ 4 + i }} ; LD.MULT R0 LR4 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_weight }}.L {{ cr.tmp }} LR0 ;;
LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR5 ; SET LR4 CR0 ;;
{% if i %}INC LR4 {{ i }} ;;{% endif %}
LD.MULT R0 LR4 {{ cr.weight }} ;;
MULT.RC.VV LR5 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_weight }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
INC LR2 1 ; INC LR4 1 ;;
{% endfor %}
BLT.S LR2 {{ lr.count }} row ;;
HALT ;;
