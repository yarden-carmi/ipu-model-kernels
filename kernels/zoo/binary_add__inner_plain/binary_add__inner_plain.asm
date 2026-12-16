{% if in0_d2 == 2 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; SET LR3 CR0 ;;
outer:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR7 {{ cr.pair_map }} ;;
    SET LR8 CR0 ; SET LR9 {{ cr.pair_map }} ;;
inner:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.operand }} ;;
    MULT.VE LR1 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.temp }} LR4 ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.sixty_four }} inner ;;
    SET LR4 CR0 ;;
    LD.MULT R0 LR4 {{ cr.temp }} ;;
    INC LR4 1 ;;
gather:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 6 ; LD.MULT R0 LR4 {{ cr.temp }} ;;
    ADDBI LRD8 2 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.sixty_four }} gather ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD6 LRD8 6 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.out_rows }} outer ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% if in0_d0 * in0_d1 * ((in0_d2 + 127) // 128) > 1 %}
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.operand }} ; SET LR3 LR2 ;;
    MULT.VE LR1 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; BLT.S LR2 {{ cr.penultimate }} loop ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR2 {{ cr.operand }} ;;
    MULT.VE LR1 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% if out0_d1 % 128 != 0 %}
    SET LR3 LR2 ;;
    INC LR3 1 ;;
zero_pad:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.out_rows }} zero_pad ;;
{% endif %}
    HALT ;;
{% endif %}
