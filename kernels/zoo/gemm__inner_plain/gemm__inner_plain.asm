    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
channel:
    SET LR4 CR0 ; SET LR5 CR0 ;;
row:
    SET LR6 LR2 ; SET LR7 LR4 ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;; INC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.scalar }}.L ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;; INC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.scalar }}.L ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;; INC LR6 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.scalar }}.L ;;
chunk:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR0 {{ cr.full }}.L ; INC LR6 1 ; INC LR7 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.pitch }} chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.scalar }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; ADD LR4 LR4 {{ cr.pitch }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.rows }} row ;;
    SET LR2 LR6 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.channels }} channel ;;
    HALT ;;
