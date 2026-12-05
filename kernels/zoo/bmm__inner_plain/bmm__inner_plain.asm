    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.b }} ;;
    DEC LR4 1 ;;
head:
    SET LR6 {{ cr.m }} ;;
row:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR7 LR2 ; SET LR8 CR0 ;;
    DEC LR8 1 ; SUB LR7 LR7 {{ cr.stride }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 {{ cr.stride }} ;;
    MULT.RC.VE LR3 LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 {{ cr.stride }} ;;
reduce:
    MULT.RC.VE LR3 LR8 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ; ADD LR7 LR7 {{ cr.stride }} ; BLT.S LR8 {{ cr.last }} reduce ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 ; DEC LR6 1 ; BNE LR6 CR1 row ;;
    INC LR3 64 ; DEC LR5 1 ; BEQ LR5 CR1 finish ;;
    BLT.S LR3 {{ cr.full }} head ;;
    SET LR3 CR0 ; INC LR2 1 ; B head ;;
finish:
    HALT ;;
