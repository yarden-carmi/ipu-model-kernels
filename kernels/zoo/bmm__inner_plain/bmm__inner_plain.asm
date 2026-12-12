    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
batch:
    SET LR6 CR0 ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR7 CR0 ;;
tile:
    ADD LR8 LR2 LR7 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ADD LR8 LR8 {{ cr.tiles }} ; INC LR9 1 ;;
reduce:
    BEQ LR9 {{ cr.s0_k }} finish ; LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ADD LR8 LR8 {{ cr.tiles }} ; INC LR9 1 ; B reduce ;;
finish:
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; BLT.S LR7 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.s0_m }} row ; ADD LR2 LR2 {{ cr.bstep }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.s0_b }} batch ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; B tile ;;
