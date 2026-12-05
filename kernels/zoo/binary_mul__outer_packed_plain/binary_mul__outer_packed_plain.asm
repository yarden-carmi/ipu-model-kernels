    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR0 {{ cr.coeff }} ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; SET LR3 CR0 ;;
    BGE.S LR0 {{ cr.limit0 }} last0 ;;
loop0:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.looplimit0 }} loop0 ;;
last0:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in1 }} LR0 ;;
    BGE.S LR0 {{ cr.limit1 }} last1 ;;
loop1:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.looplimit1 }} loop1 ;;
last1:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
