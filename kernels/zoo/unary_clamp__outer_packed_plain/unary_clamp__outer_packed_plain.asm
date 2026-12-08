{% macro compute() %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3
{% endmacro %}
    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ; SET LR5 {{ cr.slot }} ;;
{% if (numel // (in0_d2 * in0_d3)) * ((in0_d3 + [1, 128 // in0_d2] | max - 1) // ([1, 128 // in0_d2] | max)) * ((in0_d2 * ([1, 128 // in0_d2] | max) + 127) // 128) == 1 %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ;;
{% else %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ; BLT.S LR2 {{ cr.last_row }} row ;;
{% endif %}
row:
    {{ compute() }} ; INC LR2 1 ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ; BLT.S LR2 {{ cr.penultimate }} row ;;
tail:
    {{ compute() }} ; INC LR3 1 ; HALT ;;
