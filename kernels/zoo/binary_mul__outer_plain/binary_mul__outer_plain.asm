    DEC LR1 1 ; LD.MULT R0 LR0 {{ cr.coeff }} ;;
grp:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; BGE.S LR4 {{ cr.nfull }} tail ;;
full:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.nfullm1 }} full ;;
tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR5 1 ; SET LR4 CR0 ; BLT.S LR5 {{ cr.ngm1 }} grp ;;
    HALT ;;
