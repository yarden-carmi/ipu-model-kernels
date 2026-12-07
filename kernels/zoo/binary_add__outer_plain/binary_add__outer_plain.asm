    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ; SET LR3 CR1 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ; INC LR3 127 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR1 ; INC LR1 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.mask }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; SET LR1 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d0 * in0_d1 * in0_d3 * ((in0_d2 + 127) // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ; INC LR1 1 ;;
    MULT.EE LR3 {{ cr.half }} 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.last }} loop ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR1 ;;
    MULT.EE LR3 {{ cr.half }} 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; HALT ;;
