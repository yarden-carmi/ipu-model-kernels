    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 {{ cr.m }} ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR11 LR1 LR6 ; ADD LR9 LR3 LR10 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR11 LR11 {{ cr.astep }} ; ADD LR9 LR9 {{ cr.bstep }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store ;;
reduce:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.astep }} ; ADD LR9 LR9 {{ cr.bstep }} ; DEC LR12 1 ; BNE LR12 CR1 reduce ;;
store:
    INC LR10 1 ;;
    BEQ LR10 {{ cr.bstep }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC.MODP2 LR7 CR1 7 ; DEC LR8 1 ;;
    INC LR4 1 ;;
    BEQ LR8 CR0 end_head ;;
    BNE LR7 CR0 row ;;
    INC LR6 1 ; B row ;;
end_head:
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 {{ cr.astep_k }} ; ADD LR3 LR3 {{ cr.bstep_k }} ; INC LR2 1 ;;
    BLT.S LR2 LR15 head ;;
    ADD LR1 LR1 LR13 ; ADD LR3 LR3 LR14 ; SET LR2 CR0 ;;
    B head ;;
done:
    HALT ;;
