    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
head:
    SET LR6 CR0 ; SET LR7 LR1 ;;
    SET LR3 CR0 ; BEQ LR2 CR0 mask_ready ;;
    INC LR3 1 ;;
mask_ready:
    LD.MASK LR3 {{ cr.masks }} ;;
row:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; SET LR8 LR1 ; SET LR9 CR0 ; SET LR3 LR12 ;;
    DEC LR9 1 ;;
col:
    LD.MULT R0 LR8 {{ cr.in1 }} ; DEC LR3 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.dsout }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dsout }}.H ; INC LR9 1 ; ADD LR8 LR8 {{ cr.steps }}.H ; BNE LR3 CR0 col ;;
    ACTIVATE.QUANTIZE identity {{ cr.dsout }}.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.temp }} ;;
    MULT.VE LR0 {{ cr.fp_base }} 1 LR0 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.fp_top }} 1 LR0 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR6 {{ cr.bias }} ;;
    MULT.VE LR0 CR1 1 LR0 {{ cr.dsout }}.L {{ cr.qf_bias }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsout }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR6 1 ; ADD LR7 LR7 {{ cr.steps }}.L ;;
    BLT.S LR6 LR11 row ;;
    INC LR5 1 ; ADD LR2 LR2 LR13 ;;
    BEQ LR5 LR10 done ;;
    SET LR3 CR0 ;;
    INC LR3 128 ;;
    BLT.S LR2 LR3 head ;;
    DEC LR2 128 ; INC LR1 1 ; B head ;;
done:
    HALT ;;
