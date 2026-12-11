    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR10 64 ;;
head:
    SET LR7 LR2 ; SET LR8 CR0 ; SET LR12 LR13 ;;
    ADD LR7 LR7 {{ cr.keybase }} ;;
pack_keys:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR12 ;;
    ADD LR7 LR7 {{ cr.steps }} ; INC LR12 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.s0_n }} pack_keys ;;
    SET LR5 CR0 ; SET LR6 LR2 ;;
query:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR9 CR1 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dotds }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.tmp }} LR0 ; SET LR12 LR13 ; SET LR8 CR0 ; SET LR11 {{ cr.s0_n }} ;;
    DEC LR8 1 ; DEC LR11 1 ; LD.MULT R0 LR12 {{ cr.tmp }} ;;
    BEQ LR11 CR0 last_column ;;
column:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dotds }}.L ; INC LR8 1 ; INC LR12 1 ; DEC LR11 1 ; LD.MULT R0 LR12 {{ cr.tmp }} ; BLT.S CR1 LR11 column ;;
last_column:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.dotds }}.L ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.dotds }}.H {{ cr.qf_out0 }}.L {{ cr.tmp }} LR4 ;;
    LD.MULT R0 LR4 {{ cr.tmp }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.dotds }}.H {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.dotds }}.H {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dotds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR5 1 ; ADD LR6 LR6 {{ cr.steps }} ;;
    BLT.S LR5 {{ cr.s0_m }} query ;;
    INC LR1 1 ; INC.MODP2 LR9 LR10 7 ;;
    BLT.S LR1 {{ cr.s0_b }} more ;;
    HALT ;;
more:
    BNE LR9 CR0 head ;;
    INC LR2 1 ; B head ;;
