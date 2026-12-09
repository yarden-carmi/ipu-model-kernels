{% macro load_lut(table) %}
SET LR6 CR0 ;;
LD.LUT 0 {{ table }} LR6 ;;
{% for i in range(1, 5) %}
LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
group:
SET LR2 LR1 ; SET LR3 CR0 ;;
LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 LR8 ; INC LR3 1 ;;
channel:
MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 LR8 ; INC LR3 1 ; BLT.S LR3 LR12 channel ;;
MULT.RC.VS LR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{{ load_lut(cr.lut_rsqrt) }}
ACTIVATE.QUANTIZE rsqrt {{ cr.packed_ds }}.L {{ cr.wide }}.H {{ cr.tmp }} LR0 ;;
LD.MULT R0 LR0 {{ cr.tmp }} ;;
{{ load_lut(cr.lut_reciprocal) }}
MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.wide }}.H ; ACC.ADD.FIRST ;;
ACTIVATE.QUANTIZE reciprocal {{ cr.packed_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
INC LR1 1 ; INC LR4 1 ;;
BLT.S LR1 LR9 group ;;
HALT ;;
