    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; DEC LR2 1 ;;
loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{cr.row_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.row_end}} loop ;;
    HALT ;;
