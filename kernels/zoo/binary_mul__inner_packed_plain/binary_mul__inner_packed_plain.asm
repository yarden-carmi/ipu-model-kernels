    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR8 {{ cr.rows_per_channel }} ;;
    INC LR2 128 ; DEC LR8 1 ; SET LR9 {{ cr.channels }} ;;
    DEC LR9 1 ; SET LR10 LR2 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    INC LR10 128 ;;
channel:
    LD.MULT.CYCLIC LR3 {{ cr.c0 }} LR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.c1 }} LR2 ;;
    LD.MULT.CYCLIC LR3 {{ cr.c4 }} LR10 ;;
    ADD LR11 LR3 LR3 ;;
    SET LR12 LR11 ;;
    INC LR12 1 ;;
row:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR11 {{ cr.c3 }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_c3 }}.L ; ACC.ADD ; LD.MULT R1 LR12 {{ cr.c3 }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_c3 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR4 1 ; INC LR6 1 ; INC LR7 1 ; BLT.S LR6 LR8 row ;;
    INC LR3 1 ; INC LR5 1 ; BLT.S LR5 LR9 channel ;;
    HALT ;;
