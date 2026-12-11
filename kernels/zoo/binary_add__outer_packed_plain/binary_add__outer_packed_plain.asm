    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR6 CR0 ; SET LR9 CR0 ;;
    INC LR9 128 ;;
batch:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 {{ cr.odd_lane }} ;;
    ADD LR13 LR8 {{ cr.odd_block }} ; SET LR2 LR8 ;;
channel:
    SET LR1 LR2 ; SET LR3 LR13 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
pair:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR4 1 ;;
    INC LR5 1 ; BEQ LR4 {{ cr.out0_d2 }} last ;;
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR4 1 ; ADD LR1 LR1 {{ cr.blocks }} ; ADD LR3 LR3 {{ cr.blocks }} ;;
    INC LR5 1 ; BEQ LR4 {{ cr.out0_d2 }} last ;;
    BLT.S LR5 LR9 pair ;;
    LD.MULT R0 LR7 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR5 CR0 ;;
    INC LR7 1 ; B pair ;;
last:
    LD.MULT R0 LR7 {{ cr.operand }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR10 1 ; INC LR11 1 ; INC LR12 1 ;;
    INC LR7 1 ;;
    BLT.S LR11 LR9 even_ok ;;
    SET LR11 CR0 ; INC LR2 1 ;;
even_ok:
    BLT.S LR12 LR9 odd_ok ;;
    SET LR12 CR0 ; INC LR13 1 ;;
odd_ok:
    BLT.S LR10 LR15 channel ;;
    ADD LR8 LR8 {{ cr.plane }} ; INC LR6 1 ;;
    BLT.S LR6 LR14 batch ;;
    HALT ;;
