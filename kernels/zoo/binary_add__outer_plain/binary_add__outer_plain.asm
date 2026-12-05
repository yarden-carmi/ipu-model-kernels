    SET LR0 CR0 ; SET LR1 CR1 ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR1 ;;
    INC LR1 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR1 ;;
    INC LR1 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR1 ;;
    INC LR1 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR1 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.one }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.one }} ; INC LR2 128 ; SET LR3 {{ cr.chunks }} ;;
{% if out0_d2 % 128 == 0 and out0_d0 * out0_d1 * out0_d3 * ((out0_d2 + 127) // 128) > 1 %}
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR4 {{ cr.minus_one }} ; SET LR1 CR0 ;;
fast:
    MULT.VE LR2 {{ cr.half }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; INC LR1 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR4 {{ cr.fast_limit }} fast ;;
    MULT.VE LR2 {{ cr.half }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; HALT ;;
{% else %}
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR2 {{ cr.half }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% if out0_d2 % 128 == 0 %}
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% else %}
    DEC LR3 1 ; BEQ LR3 CR0 last ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B next ;;
last:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR3 {{ cr.chunks }} ;;
next:
{% endif %}
    INC LR1 1 ; BLT.S LR1 {{ cr.limit }} loop ;;
    HALT ;;
{% endif %}
