    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    SET LR8 CR13 ; SET LR9 CR13 ; SET LR10 CR13 ;;
    SET LR11 CR13 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR14 ; SET LR15 CR14 ;;
    LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR0 ;;
outer:
    SET LR3 LR1 ; SET LR4 CR0 ;;
inner:
    LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 6 ; LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds }}.H {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD12 LRD14 7 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR3 LR3 {{ cr.in0_d1 }} ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.end0 }} inner ;;
    INC LR1 1 ; BLT.S LR1 {{ cr.end1 }} outer ;;
    HALT ;;
