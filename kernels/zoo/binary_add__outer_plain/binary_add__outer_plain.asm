{% if out0_d2 % 128 == 0 and out0_d0 * out0_d1 * out0_d3 * ((out0_d2 + 127) // 128) > 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.minus_one }} ; LD.MULT R1 LR0 {{ cr.scalar }} ;;
    INC LR4 128 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
fast:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR2 1 ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_scalar }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.limit }} fast ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_scalar }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 {{ cr.minus_one }} ; LD.MULT R1 LR0 {{ cr.scalar }} ;;
    SET LR3 {{ cr.width }} ;;
    INC LR4 128 ;;
loop:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_scalar }}.L ; ACC.ADD ; INC LR2 1 ;;
{% if out0_d2 % 128 == 0 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; BLT.S LR1 {{ cr.limit }} loop ;;
{% else %}
    DEC LR3 1 ; BEQ LR3 CR0 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; B next ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR3 {{ cr.width }} ;;
next:
    INC LR1 1 ; BLT.S LR1 {{ cr.limit }} loop ;;
{% endif %}
    HALT ;;
{% endif %}
