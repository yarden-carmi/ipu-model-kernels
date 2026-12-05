    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
outer_loop:
    SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    BGE.S LR3 {{ cr.fullchunks }} tail ;;
full_loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; INC LR4 1 ; BLT.S LR3 {{ cr.full_limit }} full_loop ;;
tail:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.tail_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR2 {{ cr.outer_limit }} outer_loop ;;
    HALT ;;
