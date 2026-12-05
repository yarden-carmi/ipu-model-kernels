    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.MULT R0 LR0 {{ cr.coeff }} ; SET LR3 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.g2 }} pair ;;
    # one group a row (in0_d2 <= 128): every row's store cuts the padding, one word a row
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_part }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S {{ cr.skip0 }} LR0 stail ;;
loopS:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_part }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.looplimit0 }} loopS ;;
stail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_part }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
    # two groups a row: even rows full, odd rows cut at in0_d2 - 128
pair:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S {{ cr.skip0 }} LR0 qtail ;;
xodd:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_part }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ;;
yeven:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.looplimit0 }} xodd ;;
qtail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_part }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    HALT ;;
