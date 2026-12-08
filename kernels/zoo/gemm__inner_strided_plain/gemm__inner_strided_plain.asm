{# Walk packed output columns, accumulating each row's dot in its output lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 {{ cr.pairs }} ; DEC LR10 1 ; DEC LR0 1 ;;
pair:
    LD.MULT R0 LR0 {{ cr.w }} ; INC LR0 1 ;;
    MULT.VE LR1 CR1 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 {{ cr.m }} ; SET LR8 CR0 ;;
row:
    SET LR6 LR2 ; SET LR7 {{ cr.chunks }} ;;
dot:
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR1 ;;
    LD.MULT R0 LR0 {{ cr.w }} ; INC LR0 1 ; DEC LR7 1 ;;
    MULT.RC.VV LR1 R0 0 LR1 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR4 {{ cr.full }}.L ; INC LR6 1 ; BNE LR7 CR0 dot ;;
    ADD LR2 LR2 {{ cr.step }} ; ADD LR3 LR3 {{ cr.rem }} ; INC LR4 1 ;;
    BLT.S LR3 {{ cr.width }} no_carry ;;
    SUB LR3 LR3 {{ cr.width }} ; INC LR2 1 ;;
no_carry:
    DEC LR5 1 ; BNE LR5 CR1 row ;;
    BNE LR8 CR0 store ;;
    SET LR8 CR1 ; SET LR5 {{ cr.m }} ; SET LR2 CR0 ;;
    SET LR3 CR0 ; B row ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; DEC LR11 1 ; BNE LR11 CR1 pair ;;
    HALT ;;
