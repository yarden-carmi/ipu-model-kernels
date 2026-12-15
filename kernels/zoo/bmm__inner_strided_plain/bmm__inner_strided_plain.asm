    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR13 CR0 ;;
head:
    SET LR5 LR2 ; SET LR6 CR0 ;;
row:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; SET LR7 LR4 ; SET LR8 CR0 ;;
    DEC LR7 1 ; DEC LR8 1 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR7 1 ;;
col:
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dot }}.L ; LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.nlast }} col ;;
    LD.MULT R1 LR1 {{ cr.c2 }} ; SET LR9 CR0 ;;
    INC LR9 128 ;;
    MULT.VE LR9 CR1 0 LR0 {{ cr.outds }}.L {{ cr.qf_c2 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; ADD LR5 LR5 {{ cr.astep }} ;;
    INC LR1 1 ; INC LR6 1 ; BLT.S LR6 LR15 row ;;
    INC LR13 1 ; INC LR3 64 ; ADD LR4 LR4 {{ cr.s0_n }} ;;
    SET LR9 CR0 ;;
    INC LR9 128 ;;
    BLT.S LR3 LR9 next ;;
    SET LR3 CR0 ; INC LR2 1 ;;
next:
    BLT.S LR13 {{ cr.s0_b }} head ;;
    HALT ;;
