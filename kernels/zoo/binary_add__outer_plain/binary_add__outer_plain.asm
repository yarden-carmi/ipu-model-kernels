    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    SET LR0 CR0 ; MULT.VE LR0 CR0 0 LR1 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.unit }} ; INC LR3 128 ; SET LR4 {{ cr.groups }} ; DEC LR6 1 ;;
{% if in0_d2 % 128 == 0 %}
    SET LR5 {{ cr.rows }} ; DEC LR2 1 ;;
fast:
    LD.MULT R0 LR2 {{ cr.in0 }} ; MULT.VE LR3 {{ cr.half }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ; DEC LR5 1 ; BNE LR5 CR1 fast ;;
    HALT ;;
{% else %}
group:
    SET LR5 {{ cr.chunks }} ;;
row:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR3 {{ cr.half }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR5 1 ; BEQ LR5 CR1 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR2 1 ; INC LR6 1 ; B row ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR2 1 ; INC LR6 1 ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
{% endif %}
