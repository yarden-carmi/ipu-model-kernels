{% if in0_d1 % 128 == 0 %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ; LD.MASK LR0 {{ cr.masks }} ;;
batch:
    SET LR1 LR9 ; SET LR7 CR0 ;;
xloop:
    SET LR2 LR1 ; SET LR5 CR0 ;;
yloop:
    SET LR3 LR2 ; SET LR6 CR0 ;;
cloop:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 7 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.operand }} ; INC LR3 1 ; SET LR10 LR4 ;;
    MULT.VE LR0 CR1 7 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR4 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.rows }}.L cloop ;;
    ADD LR2 LR2 {{ cr.last_row }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.rows }}.H yloop ;;
{% if in0_d2 % 120 != 0 %}
pad_y:
    SET LR6 CR0 ;;
pad_c:
    SET LR10 LR4 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.zero_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR4 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.rows }}.L pad_c ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.penultimate_row }}.H pad_y ;;
{% endif %}
    ADD LR1 LR1 {{ cr.rows }}.L ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.penultimate_row }}.L xloop ;;
    ADD LR9 LR9 {{ cr.planes }} ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.tail }}.H batch ;;
{% endif %}
    HALT ;;
