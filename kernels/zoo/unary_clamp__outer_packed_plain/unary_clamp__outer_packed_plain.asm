    LD.LUT 0 {{ cr.lut_exp2 }} LR7 ;;
{% for i in range(1, 5) %}
    INC LR7 1 ; LD.LUT {{ i }} {{ cr.lut_exp2 }} LR7 ;;
{% endfor %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.floor_scalar }} 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active_full }}.H {{ cr.qf_in0 }}.L {{ cr.work }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.work }} ;;
    SET LR4 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
height:
    SET LR1 LR4 ;;
{% for w in range(in0_d3) %}
{% if w % 4 == 0 %}
    SET LR2 CR0 ;;
    INC LR2 {{ w // 4 }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% endif %}
    MULT.EE LR1 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 {{ (w % 4) * in0_d2 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.active_full }}.H {{ cr.qf_in0 }}.L ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ cr.store_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR1 LR4 ;;
{% endfor %}
    INC LR4 1 ; BLT.S LR4 LR6 height ;;
    HALT ;;
