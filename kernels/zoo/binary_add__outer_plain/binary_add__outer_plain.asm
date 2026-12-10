    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR2 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; INC LR2 128 ; SET LR3 {{ cr.corr }} ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
slice_start:
{% for i in range(in0_d1 - 1) %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} {% if i == 0 %} ; SUB LR3 LR3 {{ cr.corr }} {% else %} ; ADD LR3 LR3 {{ cr.step }} {% endif %} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 {% if i == in0_d1 - 2 %} ; BLT.S LR8 {{ cr.sm1 }} last_normal {% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR3 LR3 {{ cr.step }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    HALT ;;
last_normal:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR1 {{ cr.operand }} ; ADD LR3 LR3 {{ cr.step }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR6 1 ; INC LR8 1 ; BLT.S LR6 {{ cr.d3m1 }} slice_start ;;
    ADD LR3 LR3 {{ cr.d0corr }} ; INC LR7 1 ; SET LR6 CR0 ; BLT.S LR7 {{ cr.d0m1 }} slice_start ;;
    HALT ;;
