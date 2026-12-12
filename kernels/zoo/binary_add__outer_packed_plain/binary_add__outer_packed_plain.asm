    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
{% for i in range(1, 5) %}
    INC LR0 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ; INC LR2 128 ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; DEC LR1 1 ;;
{% if out0_d0 * out0_d3 * ((out0_d2 + (128 // out0_d1) - 1) // (128 // out0_d1)) > 1 %}
row:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR2 {{ cr.three }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR3 {{ cr.limit }} row ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR2 {{ cr.three }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
