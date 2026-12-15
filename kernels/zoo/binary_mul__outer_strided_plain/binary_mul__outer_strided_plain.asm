    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; DEC LR2 1 ;;
head:
    SET LR6 LR3 ; SET LR7 CR0 ; SET LR8 CR0 ;;
feature:
    SET LR9 LR6 ; SET LR10 LR7 ; SET LR11 CR0 ;;
tile:
    LD.MULT R0 LR10 {{ cr.in1 }} ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR12 ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR9 1 ; INC LR10 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.tilelimit }} tile ;;
    ADD LR6 LR6 {{ cr.stride2 }} ; ADD LR7 LR7 {{ cr.tiles }} ; INC LR8 1 ; BLT.S LR8 {{ cr.features }} feature ;;
    ADD LR3 LR3 {{ cr.headstep2 }} ; INC LR5 1 ; BLT.S LR5 {{ cr.heads2 }} head ;;
    HALT ;;
