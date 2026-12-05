    DEC LR1 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; BGE.S LR0 {{ cr.limit }} last ;;
loop:
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.looplimit }} loop ;;
last:
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
