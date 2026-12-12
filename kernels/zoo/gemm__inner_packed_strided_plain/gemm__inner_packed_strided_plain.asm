{% for i in range(5) %}
{% if i %}INC LR14 1 ;{% endif %} LD.LUT {{ i }} CR0 LR14 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.rows }} ;;
SET LR4 CR0 ;;
tile:
SET LR5 CR0 ; SET LR6 {{ cr.s0_k }} ; SET LR3 {{ cr.minusone }} ;;
LD.MULT R0 LR5 {{ cr.in0 }} ;;
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
MULT.RC.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% if in0_d2 == 1 and 2 <= in0_d3 <= 128 and s0_k % in0_d3 == 0 and s0_k // in0_d3 <= 32 %}
{% for chunk in range(s0_k // in0_d3) %}
{% if chunk %}INC LR5 1 ; SET LR3 {{ cr.minusone }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;{% endif %}
fast_mac_{{ chunk }}:
MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR15 fast_mac_{{ chunk }} ;;
{% endfor %}
{% else %}
mac:
MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; DEC LR6 1 ;;
BEQ LR6 CR0 finish ;;
BNE LR3 {{ cr.last }} same ;;
SET LR3 {{ cr.minusone }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
same:
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; B mac ;;
{% endif %}
finish:
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR1 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR1 {{ cr.in1 }} ;;
MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.scratch_qf }}.L {{ cr.tmp }} LR1 ;;
INC LR1 1 ; DEC LR2 1 ; BNE LR2 CR1 tile ;;
SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;; INC LR3 128 ;;
MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ;;
{% for i in range((s2_channels + 127) // 128) %}
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
MULT.RC.VS LR3 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.full }}.L ; INC LR1 1 ;;
{% endfor %}
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.scratch_qf }}.L {{ cr.tmp }} LR1 ;;
LD.MULT R0 LR1 {{ cr.tmp }} ;;
LD.MULT.CYCLIC LR12 CR0 LR0 ;;
MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ;;
LD.MULT R0 LR13 CR0 ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.scratch_qf }}.L {{ cr.tmp }} LR1 ;;
LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
SET LR1 CR0 ; SET LR2 CR0 ;; INC LR2 4 ;;
{% for i in range((s2_channels + 127) // 128) %}
LD.MULT R0 LR1 {{ cr.tmp }} ;;
MULT.RC.VV LR3 R0 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR2 ;;
LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR11 CR0 ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
INC LR1 1 ; INC LR11 1 ;;
{% endfor %}
HALT ;;
