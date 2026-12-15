    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR15 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
batch:
    SET LR4 CR0 ;;
row:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR15 ; SET LR5 LR1 ; SET LR6 CR0 ;;
tile:
    SET LR7 CR0 ; SET LR8 {{ cr.s0_n }} ;;
    SUB LR8 LR8 LR6 ;;
    BLE.S LR8 LR14 width_ready ;;
    SET LR8 LR14 ;;
width_ready:
    DEC LR7 1 ; SET LR9 LR8 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    DEC LR9 3 ;;
    BEQ LR8 CR1 column_last ;;
column:
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.ktail }}.L ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR5 1 ; INC LR7 1 ; BLT.S LR7 LR9 column ;;
column_last:
    MULT.RC.VV LR15 R0 0 LR15 {{ cr.ktail }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.ktail }}.L ; INC LR5 1 ; INC LR7 1 ;;
    ADD LR6 LR6 LR8 ;;
    BEQ LR6 {{ cr.s0_n }} store_tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR15 ;;
    LD.MULT R0 LR15 {{ cr.tmp }} ;;
    MULT.VE LR15 {{ cr.scale }} 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; B tile ;;
store_tail:
    ACTIVATE.QUANTIZE identity {{ cr.ntail }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR15 ;;
    LD.MULT R0 LR15 {{ cr.tmp }} ;;
    MULT.VE LR15 {{ cr.scale }} 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ntail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR0 1 ; INC LR4 1 ;;
    BLE.S LR4 {{ cr.limits }}.L row ;;
    ADD LR1 LR1 {{ cr.s0_n }} ; INC LR2 1 ;;
    BLE.S LR2 {{ cr.limits }}.H batch ;;
    HALT ;;
