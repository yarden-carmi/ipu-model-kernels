{% if broadcast == 'scalar' %}
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; SET LR1 CR0 ; INC LR2 128 ;;
{% else %}
    INC LR2 128 ;;
{% endif %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
loop:
{% if broadcast == 'row' %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; LD.MULT R1 LR1 {{ cr.operand }} ;;
    MULT.VE LR2 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.last }} loop ;;
{% else %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ;;
    MULT.EE LR2 {{ cr.half }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.last }} loop ;;
{% endif %}
    HALT ;;
