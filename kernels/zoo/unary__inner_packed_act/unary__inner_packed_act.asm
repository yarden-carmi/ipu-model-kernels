{% set n = [16, 128 // in0_d3, in0_d2] | min // ([2, 128 // in0_d3, in0_d2] | min) %}
{% macro compute(nextrow=false) %}
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; ADD LR5 LR5 {{ cr.step }} {% if nextrow %}; INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BLT.S LR3 {{ cr.penultimate }} row{% endif %} ;;
{% endmacro %}
    SET LR2 {{ cr.minus_one }} ; SET LR3 CR0 ; SET LR0 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
row:
    SET LR5 {{ cr.neg_step }} ;;
{% for i in range(n) %}{{ compute(i == n - 1) }}{% endfor %}
    SET LR5 {{ cr.neg_step }} ;;
{% for i in range(n) %}{{ compute() }}{% endfor %}
    HALT ;;
