    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.sizes }}.L ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR10 CR0 ; INC LR5 253 ;;
    INC LR10 128 ;;
head:
    SET LR7 {{ cr.sizes }}.H ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR8 LR2 ; SET LR9 CR0 ;;
    INC LR1 1 ;;
    LD.MULT R1 LR1 {{ cr.in0 }} ;;
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR6 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ADD LR8 LR8 {{ cr.step }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
reduce:
    MULT.RC.VE LR6 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ; ADD LR8 LR8 {{ cr.step }} ; INC LR9 1 ; BLT.S LR9 LR5 reduce ;;
    INC LR9 1 ;;
    MULT.RC.VE LR6 LR9 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 row ;;
    DEC LR4 1 ;;
    BEQ LR4 CR0 done ;;
    INC LR6 64 ;;
    BLT.S LR6 LR10 head ;;
    SET LR6 CR0 ; INC LR2 1 ; B head ;;
done:
    HALT ;;
