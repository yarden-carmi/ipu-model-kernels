    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR8 128 ; DEC LR2 1 ; LD.MULT.CYCLIC LR0 {{ cr.w }} LR8 ;;
outer:
    SET LR4 CR0 ; SET LR6 CR0 ;;
channel:
    SET LR5 LR1 ; LD.MULT R0 LR6 {{ cr.w }} ; INC LR6 1 ;;
    MULT.RC.VE LR8 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR11 CR0 ;;
block:
    LD.MULT R0 LR6 {{ cr.w }} ; INC LR6 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR11 1 ; BLT.S LR11 LR14 block ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.nm1 }} channel ;;
    INC LR1 1 ; INC LR3 1 ; INC LR9 1 ; BLT.S LR9 {{ cr.pitchm1 }} outer ;;
    ADD LR1 LR1 {{ cr.batch_skip }} ; SET LR9 CR0 ; BLT.S LR3 LR15 outer ;;
    HALT ;;
