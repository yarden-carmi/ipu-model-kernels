    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;; LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ;; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    SET LR0 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.unit }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.unit }} ;;
{% if in0_d2 % 128 == 0 %}
    SET LR2 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    DEC LR2 1 ;;
{% if in0_d0 * in0_d1 * in0_d3 * ((in0_d2 + 127) // 128) > 1 %}
row_fast:
    MULT.EE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BLT.S LR1 {{ cr.penultimate }} row_fast ;;
{% endif %}
    MULT.EE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; HALT ;;
{% else %}
    SET LR3 {{ cr.chunks }} ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    MULT.EE LR0 {{ cr.half }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BEQ LR3 CR1 tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    DEC LR3 1 ; B next ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; SET LR3 {{ cr.chunks }} ;;
next:
    INC LR1 1 ; BLT.S LR1 {{ cr.last }} row ;;
    HALT ;;
{% endif %}
