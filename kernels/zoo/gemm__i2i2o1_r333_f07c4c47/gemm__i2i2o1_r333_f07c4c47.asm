    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR15 LR13 ; SET LR9 CR0 ; SET LR10 LR12 ;;
    DEC LR5 1 ;;
feature:
    SET LR8 LR1 ; SET LR11 {{ cr.tiles }} ;;
tile:
    LD.MULT.CYCLIC LR9 {{ cr.w }} LR0 ; SET LR2 LR8 ; SET LR3 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; SET LR6 {{ cr.width }} ;;
    BEQ LR11 CR1 last_width ;;
    B pixels ;;
last_width:
    SET LR6 {{ cr.tail }} ;;
pixels:
    SET LR4 LR9 ; SET LR7 {{ cr.chunks }} ;;
dot:
    INC LR4 1 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR3 {{ cr.full }}.L ; DEC LR7 1 ; BNE LR7 CR1 dot ;;
    INC LR3 1 ; DEC LR6 1 ; BNE LR6 CR1 pixels ;;
    DEC LR11 1 ; BEQ LR11 CR1 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; ADD LR9 LR9 {{ cr.wstride }} ; DEC LR10 1 ; BNE LR10 CR1 feature ;;
    ADD LR1 LR1 {{ cr.batchstride }} ; SET LR9 CR0 ; SET LR10 LR12 ;;
    DEC LR15 1 ; BNE LR15 CR1 feature ;;
    HALT ;;
