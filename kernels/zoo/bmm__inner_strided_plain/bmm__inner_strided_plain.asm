    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR13 CR0 ;;
head:
    SET LR4 CR0 ;;
col:
    LD.MASK LR4 {{ cr.masks }} ; SET LR5 LR2 ; SET LR6 CR0 ;;
row:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR9 LR8 ; SET LR10 LR3 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; SET LR11 CR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.dot }}.L ; INC LR9 1 ; INC LR11 1 ;;
kloop:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.dot }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR6 {{ cr.dot }}.L ; INC LR9 1 ; INC LR10 1 ; INC LR11 1 ;;
    BLT.S LR11 {{ cr.s0_m }} kloop ;;
    ADD LR5 LR5 {{ cr.astep }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.s0_m }} row ;;
    LD.MULT R1 LR1 {{ cr.c2 }} ; SET LR7 CR0 ;;
    INC LR7 128 ;;
    MULT.VE LR7 CR1 7 LR0 {{ cr.outds }}.L {{ cr.qf_c2 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.s0_n }} col ;;
    INC LR13 1 ; INC LR3 64 ; ADD LR8 LR8 {{ cr.s0_m }} ;;
    BLT.S LR3 LR7 next ;;
    SET LR3 CR0 ; INC LR2 1 ;;
next:
    BLT.S LR13 {{ cr.s0_b }} head ;;
    HALT ;;
