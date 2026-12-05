    SET LR5 CR0 ; SET LR4 CR0 ; SET LR6 {{ cr.minusone }} ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
loop:
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.operand }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; BEQ LR5 {{ cr.last }} done ;;
    INC LR5 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.last_period }} load ;;
    SET LR4 CR0 ;;
load:
    LD.MULT R0 LR5 {{ cr.in0 }} ; BEQ CR0 CR0 loop ;;
done:
    HALT ;;
