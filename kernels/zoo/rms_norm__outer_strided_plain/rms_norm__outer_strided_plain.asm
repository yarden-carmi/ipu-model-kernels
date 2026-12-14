{% for i in range(5) %}
{% if i %}INC LR6 1 ;{% endif %} LD.LUT {{ i }} CR0 LR6 ;;
{% endfor %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
INC LR3 1 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.scratch_qf }}.L {{ cr.tmp }} LR3 ;;
LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.scratch_qf }}.L {{ cr.tmp }} LR3 ;;
LD.MULT R0 LR3 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.tiny }} 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.scratch_qf }}.L {{ cr.tmp }} LR3 ;;
SET LR7 CR0 ;;
row_loop:
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR4 CR0 ; SET LR5 LR1 ;;
{% if width > 128 %}
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.full }}.L ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
{% if width > 256 %}
sum_loop:
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR5 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; BLT.S LR4 {{ cr.last3 }} sum_loop ;;
{% endif %}
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ;;
{% else %}
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.full }}.H ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
MULT.RC.VS LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.H ;;
{% endif %}
ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ cr.scratch_qf }}.L {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.EE LR0 {{ cr.invwidth }} 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
MULT.VE LR0 {{ cr.epsilon }} 0 LR0 {{ cr.full }}.L {{ cr.scratch_qf }}.L ; ACC.ADD ;;
ACTIVATE.QUANTIZE rsqrt {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ; SET LR4 CR0 ;;
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% if width > 128 %}
output_loop:
MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR1 ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR4 {{ cr.last2 }} output_loop ;;
{% else %}
SET LR8 {{ cr.maplo }} ; SET LR9 {{ cr.maphi }} ;;
SET LR10 LR8 ; SET LR11 LR9 ;;
ADD LR10 LR10 LR8 ;;
ADD LR11 LR11 LR9 ;;
{% macro scatter(advance) %}
MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 {% if advance %}; ADDBI LRD8 8 ; ADDBI LRD10 16 {% endif %} ;;
{% endmacro %}
{% for i in range(8) %}{{ scatter(i != 0) }}{% endfor %}
SET LR8 {{ cr.maplo }} ; SET LR9 {{ cr.maphi }} ;;
SET LR10 LR8 ; SET LR11 LR9 ;;
ADD LR10 LR10 LR8 ;;
ADD LR11 LR11 LR9 ;;
ADDBI LRD10 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
{% for i in range(8) %}{{ scatter(i != 0) }}{% endfor %}
INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR7 1 ; BLT.S LR7 {{ cr.lastrow }} next_row ;;
HALT ;;
next_row:
INC LR2 1 ; B row_loop ;;
{% endif %}
{% if width > 128 %}
MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR1 ; INC LR1 1 ; INC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; BLT.S LR7 {{ cr.lastrow }} row_loop ;;
HALT ;;
{% endif %}
