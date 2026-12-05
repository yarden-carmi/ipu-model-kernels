{% macro load_lut(table) %}
SET LR4 CR0 ;;
LD.LUT 0 {{ table }} LR4 ;;
INC LR4 1 ;;
LD.LUT 1 {{ table }} LR4 ;;
INC LR4 1 ;;
LD.LUT 2 {{ table }} LR4 ;;
INC LR4 1 ;;
LD.LUT 3 {{ table }} LR4 ;;
INC LR4 1 ;;
LD.LUT 4 {{ table }} LR4 ;;
{% endmacro %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
pixel:
{{ load_lut(cr.lut_rsqrt) }}
SET LR3 {{ cr.chunks }} ;;
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
INC LR1 1 ; DEC LR3 1 ;;
BEQ LR3 CR0 single ;;
MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 CR15.L ;;
more:
LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
INC LR1 1 ; DEC LR3 1 ;;
BEQ LR3 CR0 last ;;
MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 CR15.L ;;
BEQ CR0 CR0 more ;;
last:
MULT.RC.VS LR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.tail }}.L ; ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
BEQ CR0 CR0 finish ;;
single:
MULT.RC.VS LR0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.tail }}.L ; ACTIVATE.QUANTIZE rsqrt {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
finish:
{{ load_lut(cr.lut_reciprocal) }}
LD.MULT R0 LR0 {{ cr.tmp }} ;;
MULT.VE LR0 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE reciprocal {{ cr.one }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
INC LR2 1 ;;
BLT.S LR2 {{ cr.rows }} pixel ;;
HALT ;;
