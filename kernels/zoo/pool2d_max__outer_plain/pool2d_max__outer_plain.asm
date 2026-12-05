    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; DEC LR1 1 ;;
row:
    SET LR3 CR0 ;;
pixel:
    ADD LR4 LR0 {{ cr.width }} ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
    INC LR0 1 ;;
    MULT.VE LR5 CR1 0 LR5 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX.FIRST ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    MULT.VE LR5 CR1 0 LR5 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR5 CR1 0 LR5 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
    MULT.VE LR5 CR1 0 LR5 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ; INC LR0 1 ; INC LR3 1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BLT.S LR3 {{ cr.ow }} pixel ;;
    ADD LR0 LR0 {{ cr.width }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.oh }} row ;;
    HALT ;;
