    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT.CYCLIC LR0 {{cr.in0}} LR0 ;;
    DEC LR1 1 ; SET LR4 CR0 ;;
group:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.in0}} LR0 ; INC LR2 1 ; BLT.S LR2 {{cr.groups_limit}} group ;;
    HALT ;;
