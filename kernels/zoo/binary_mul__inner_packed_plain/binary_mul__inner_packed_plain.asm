    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    DEC LR1 1 ; SET LR5 {{ cr.Rm1 }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
loop0:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.dsA }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dsA }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.looplimit0 }} loop0 ;;
last0:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.dsA }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.dsA }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; BEQ LR5 CR0 done ;;
    SET LR6 CR0 ; SET LR7 CR0 ;;
    DEC LR6 1 ;;
tailL:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; ADD LR6 LR6 {{ cr.Ro }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.dsT }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.dsT }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; ADD LR5 LR5 {{ cr.Ro }} ; INC LR7 1 ; BLT.S LR7 {{ cr.Gm1 }} tailL ;;
done:
    HALT ;;
