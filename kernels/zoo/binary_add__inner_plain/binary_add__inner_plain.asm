    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR9 {{ cr.dims }}.L ; SET LR13 CR0 ;;
    INC LR13 128 ;;
batch:
    SET LR10 {{ cr.dims }}.H ; SET LR2 CR0 ; SET LR12 CR0 ;;
row:
    ADD LR11 LR3 LR12 ; SET LR5 LR2 ;;
    SET LR4 LR11 ;;
    SET LR7 {{ cr.width }}.L ; SET LR8 CR0 ; SET LR6 CR0 ;;
gather:
    LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR6 {{ cr.scalar }}.L ; DEC LR7 1 ; INC LR8 1 ;;
    INC LR6 1 ; BEQ LR8 {{ cr.settings }}.L group_next ;;
    ADD LR5 LR5 {{ cr.lanestep }}.L ; ADD LR4 LR4 {{ cr.lanestep }}.H ;;
    BLT.S LR5 LR13 moved ;;
    DEC LR5 128 ; INC LR4 1 ; B moved ;;
group_next:
    ADD LR11 LR11 {{ cr.settings }}.H ; SET LR5 LR2 ; SET LR8 CR0 ;;
    SET LR4 LR11 ;;
moved:
    BEQ LR7 CR0 store_tail ;;
    BLT.S LR6 LR13 gather ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR15 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; SET LR6 CR0 ;;
    INC LR1 1 ; B gather ;;
store_tail:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR15 LR1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ;;
    INC LR1 1 ;;
    INC LR2 1 ; DEC LR10 1 ;;
    BLT.S LR2 LR13 row_check ;;
    SET LR2 CR0 ; INC LR12 1 ;;
row_check:
    BNE LR10 CR0 row ;;
    ADD LR3 LR3 {{ cr.batchstep }}.L ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;
