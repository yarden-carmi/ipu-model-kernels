    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ;;
head:
    SET LR4 LR1 ; SET LR5 CR0 ;;
stage:
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in0 }}.L {{ cr.scratch }} LR5 ; ADD LR4 LR4 {{ cr.arows }} ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.m }} stage ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
row:
    LD.MULT R0 LR4 {{ cr.scratch }} ; SET LR8 LR1 ; SET LR9 CR0 ;;
column:
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.dotds }}.L ; ADD LR8 LR8 {{ cr.brows }} ; INC LR9 1 ;;
    INC LR7 1 ;;
    BNE LR7 LR11 not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR7 CR0 ;;
    INC LR3 1 ;;
not_full:
    BLT.S LR9 {{ cr.n }} column ;;
    INC LR4 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.m }} row ;;
    BEQ LR7 CR0 head_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
head_done:
    INC LR6 1 ; ADD LR2 LR2 {{ cr.k }} ;;
    BLT.S LR2 LR11 head_check ;;
    DEC LR2 128 ; INC LR1 1 ;;
head_check:
    BLT.S LR6 {{ cr.b }} head ;;
    HALT ;;
