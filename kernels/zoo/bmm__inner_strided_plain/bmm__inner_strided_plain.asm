    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR10 64 ;;
head:
    SET LR4 CR0 ;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
tile:
    ADD LR5 LR3 LR4 ; SET LR6 LR2 ;;
    SET LR7 {{ cr.s0_k }} ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
    DEC LR6 1 ; DEC LR7 2 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR6 1 ; ADD LR5 LR5 {{ cr.tiles }} ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ;;
reduce:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ; ADD LR5 LR5 {{ cr.tiles }} ; DEC LR7 1 ; LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR0 ; BGT.S LR7 CR1 reduce ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.scaled }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.scaled }} ; SET LR11 CR0 ;;
    INC LR11 128 ;;
    MULT.VE LR11 {{ cr.eighth }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ;;
    INC LR4 1 ; BLT.S LR4 {{ cr.last_tile }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B stored ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
stored:
    INC LR8 1 ; BLT.S LR4 {{ cr.tiles }} tile ;;
    ADD LR3 LR3 LR15 ; INC LR9 1 ; BEQ LR9 {{ cr.last_head }} done ;;
    INC LR2 64 ; BLT.S LR2 LR10 head ;;
    SET LR2 CR0 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
