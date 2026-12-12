    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
outer:
    SET LR4 LR1 ; SET LR6 CR0 ;;
inner:
    LD.MULT R0 LR4 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR3 1 ; ACTIVATE.QUANTIZE identity {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; ADD LR4 LR4 {{ cr.step }} ; INC LR6 1 ; BLT.S LR6 LR12 inner ;;
    INC LR1 1 ; INC LR7 1 ; BLT.S LR7 LR13 outer ;;
    HALT ;;
