    SET LR0 CR0 ; SET LR1 CR0 ; LD.MULT R0 LR0 {{ cr.coeff }} ;;
    DEC LR1 1 ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; SET LR8 CR0 ;;
    INC LR8 128 ; SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR8 ; INC LR1 1 ; INC LR4 2 ;;
    DEC LR2 1 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    INC LR5 64 ;;
    BGE.S LR6 {{ cr.looplimit }} last ;;
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR6 1 ;;
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on_inv LR4 ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR8 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR6 {{ cr.looplimit }} loop ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR0 ;;
    MULT.RC.VV LR5 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on_inv LR4 ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    HALT ;;
