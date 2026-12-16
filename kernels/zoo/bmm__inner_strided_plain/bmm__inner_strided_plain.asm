    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ;;
    INC LR13 64 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 {{ cr.s0_k }} ;;
    SET LR0 CR0 ;;
    SET LR15 LR2 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; BEQ LR12 LR13 aligned64 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
reduce:
    BEQ LR12 CR0 finish ; INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 no_reload ; INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
no_reload:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ; B reduce ;;
aligned64:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; SET LR12 LR13 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 2 ;;
aligned64_loop:
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; DEC LR12 1 ; BGT.S LR12 CR1 aligned64_loop ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; B finish ;;
finish:
    LD.MULT R1 LR4 {{ cr.operand }} ; SET LR0 CR0 ;;
    INC LR0 128 ;;
    MULT.VE LR0 CR1 0 LR12 {{ cr.dsfull }}.L {{ cr.qf_operand }}.L ; ACC.ADD ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ;;
    INC LR4 1 ;;
    BLT.S LR8 {{ cr.s0_m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.s0_b }} done ;;
    SUB LR3 LR9 LR10 ; ADD LR2 LR2 {{ cr.s0_k }} ; SET LR11 CR0 ;;
    INC LR3 1 ; INC LR11 128 ;;
normalize:
    BLT.S LR2 LR11 head ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B normalize ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
