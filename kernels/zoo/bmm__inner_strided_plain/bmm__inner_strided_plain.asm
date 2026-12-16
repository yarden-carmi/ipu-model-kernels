    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;; INC LR8 128 ;;
head:
    SET LR9 LR1 ; SET LR10 CR0 ;;
row:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; SET LR11 LR2 ; SET LR12 CR0 ;; DEC LR12 1 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
dot:
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.dotds }}.L ; LD.MULT R0 LR11 {{ cr.in1 }} ; INC LR11 1 ; INC LR12 1 ; BLT.S LR12 LR13 dot ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.dotds }}.L ; INC LR12 1 ;;
    LD.MULT R1 LR4 {{ cr.bias }} ;;
    MULT.VE LR8 CR1 0 LR0 CR15.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR9 LR9 {{ cr.astep }} ; INC LR10 1 ; BLT.S LR10 LR14 next_row ;;
    INC LR4 1 ; B next_head ;;
next_row:
    INC LR4 1 ; B row ;;
next_head:
    INC LR3 {{ s0_k }} ; INC LR5 1 ; ADD LR2 LR2 {{ cr.s0_n }} ;;
    BLT.S LR3 LR8 check_head ;;
    DEC LR3 128 ; INC LR1 1 ;;
check_head:
    BLT.S LR5 {{ cr.s0_b }} head ;;
    HALT ;;
