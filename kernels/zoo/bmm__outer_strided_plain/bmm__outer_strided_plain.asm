    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.s0_b }} ;;
    SET LR6 CR0 ;;
head:
    SET LR13 {{ cr.s0_m }} ;;
row:
    SET LR8 LR1 ; SET LR9 LR3 ; SET LR11 {{ cr.s0_k }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; INC LR9 1 ; DEC LR11 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
loop:
    LD.MULT R0 LR8 {{ cr.in0 }} ; BEQ LR11 CR1 final_k ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; INC LR9 1 ; DEC LR11 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; B loop ;;
final_k:
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    LD.MULT R1 LR4 {{ cr.operand }} ; SET LR10 CR0 ;;
    INC LR10 128 ;;
    MULT.VE LR10 CR1 0 LR0 {{ cr.width }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    ADD LR1 LR1 {{ cr.s0_k }} ; INC LR6 1 ;;
    SET LR7 CR0 ;;
    INC LR7 {{ in0_d2 // s0_k }} ;;
    BLT.S LR6 LR7 row_ready ;;
    SET LR6 CR0 ; SUB LR1 LR1 {{ cr.in0_d2 }} ; INC LR2 1 ;;
row_ready:
    DEC LR13 1 ; BNE LR13 CR1 row ;;
    DEC LR5 1 ; BEQ LR5 CR1 done ;;
    ADD LR3 LR3 {{ cr.s0_k }} ; B head ;;
done:
    HALT ;;
