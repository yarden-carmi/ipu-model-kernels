{% macro calculate(q, tag, result) %}
{% for i in range(5) %}
{% if i %}INC LR14 1 ;{% endif %} LD.LUT {{ i }} CR0 LR14 ;;
{% endfor %}
DEC LR14 4 ;;
SET LR3 LR1 ; SET LR4 {{ cr.channels }} ;;
LD.MULT R0 LR3 {{ cr.in0 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
maxloop_{{ tag }}:
LD.MULT R0 LR3 {{ cr.in0 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
MULT.VE LR0 {{ cr.neg }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ADD LR3 LR3 {{ cr.pitch }} ; DEC LR4 1 ; BNE LR4 CR1 maxloop_{{ tag }} ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.q }}.{{ q }} {{ cr.tmp }} LR0 ;;
ACTIVATE.QUANTIZE reciprocal {{ cr.full }}.L {{ cr.q }}.{{ q }} {{ cr.tmp }} LR2 ;;
SET LR3 LR1 ; SET LR4 {{ cr.channels }} ;;
SET LR5 CR1 ; SET LR6 CR0 ;;
INC LR5 1 ;;
normloop_{{ tag }}:
LD.MULT R0 LR3 {{ cr.in0 }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.q }}.{{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR2 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.q }}.{{ q }} ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.q }}.{{ q }} {{ cr.norm }} LR6 ;;
INC LR6 1 ; ADD LR3 LR3 {{ cr.pitch }} ; DEC LR4 1 ; BNE LR4 CR1 normloop_{{ tag }} ;;
SET LR6 CR0 ; SET LR4 {{ cr.channels }} ;;
LD.MULT.CYCLIC LR6 {{ cr.norm }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.q }}.{{ q }} ; ACC.ADD.FIRST ; INC LR6 1 ; DEC LR4 1 ;;
BEQ LR4 CR0 sums_done_{{ tag }} ;;
sumloop_{{ tag }}:
LD.MULT.CYCLIC LR6 {{ cr.norm }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.q }}.{{ q }} ; ACC.ADD ; INC LR6 1 ; DEC LR4 1 ; BNE LR4 CR1 sumloop_{{ tag }} ;;
sums_done_{{ tag }}:
{% for i in range(5) %}
{% if i %}INC LR15 1 ;{% endif %} LD.LUT {{ i }} CR0 LR15 ;;
{% endfor %}
DEC LR15 4 ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.q }}.{{ q }} {{ cr.tmp }} LR5 ;;
SET LR6 LR5 ;;
INC LR6 1 ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.q }}.{{ q }} {{ cr.tmp }} LR6 ;;
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR6 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.q }}.{{ q }} ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.q }}.{{ q }} {{ cr.tmp }} LR5 ;;
LD.MULT.CYCLIC LR5 {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.q }}.{{ q }} ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.q }}.{{ q }} {{ cr.tmp }} {{ result }} ;;
{% endmacro %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR1 ;;
row:
SET LR7 CR1 ;;
INC LR7 3 ;;
{{ calculate('L', 'a', 'LR7') }}
INC LR7 1 ;;
{{ calculate('H', 'b', 'LR7') }}
DEC LR7 1 ;;
LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.q }}.L ; ACC.ADD.FIRST ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.q }}.L ; ACC.ADD ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.q }}.L ; ACC.ADD ; INC LR7 1 ;;
LD.MULT R0 LR7 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.q }}.H ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
INC LR1 1 ;;
BLT.S LR1 {{ cr.total }} row ;;
HALT ;;
