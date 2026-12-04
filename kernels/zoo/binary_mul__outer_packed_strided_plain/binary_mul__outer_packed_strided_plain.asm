    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR1 1 ;;
batch:
    SET LR5 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ;;
    BGE.S LR5 {{ cr.batch_limit }} last ;;
row:
    MULT.RC.VE LR3 {{ cr.scalar }} 0 LR3 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR3 ; INC LR0 1 ; INC LR1 1 ; INC LR5 1 ; BLT.S LR5 {{ cr.loop_limit }} row ;;
last:
    MULT.RC.VE LR3 {{ cr.scalar }} 0 LR3 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ADD LR2 LR2 {{ cr.input_rows }} ; INC LR4 1 ;;
    SET LR0 LR2 ; BLT.S LR4 {{ cr.in0_d0 }} batch ;;
    HALT ;;
