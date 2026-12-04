    SET LR0 CR0 ; SET LR3 CR0 ; DEC LR1 1 ; LD.MULT R0 LR0 {{ cr.coeff }} ;;
fetch:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; BGE.S LR4 {{ cr.innerlim }} partial ;;
inner:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.innerlast }} inner ;;
partial:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_part }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; SET LR4 CR0 ; BLT.S LR3 {{ cr.limit0 }} fetch ;;
    HALT ;;
