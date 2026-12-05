    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ; LD.MULT R0 LR0 {{ cr.coeff }} ;;
    DEC LR0 1 ; DEC LR1 1 ; SET LR4 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; BGE.S LR5 {{ cr.nfull }} pal ;;
fl:
    MULT.RC.VV LR5 R0 0 LR5 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.limitF }} fl ;;
    MULT.RC.VV LR5 R0 0 LR5 {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; INC LR1 1 ; SET LR4 CR0 ; BLT.S LR1 {{ cr.limitT }} fl ;;
pfl:
    MULT.RC.VV LR5 R0 0 LR5 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.limitF }} pfl ;;
    MULT.RC.VV LR5 R0 0 LR5 {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
pal:
    MULT.RC.VV LR5 R0 0 LR5 {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; INC LR0 1 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.looplimit0 }} pal ;;
    MULT.RC.VV LR5 R0 0 LR5 {{ cr.ds_tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
