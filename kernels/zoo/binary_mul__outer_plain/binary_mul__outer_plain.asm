    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.coeff }} ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; DEC LR3 1 ;;
    SET LR4 CR1 ;;
head:
    SET LR6 CR1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    BGE.S LR6 {{ cr.per0 }} end0 ;;
loop0:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.last0 }} loop0 ;;
end0:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR6 CR1 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR2 1 ;;
    BGE.S LR6 {{ cr.per1 }} end1 ;;
loop1:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR2 1 ; INC LR3 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.last1 }} loop1 ;;
end1:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.in0_d0 }} head ;;
    HALT ;;
