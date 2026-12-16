    SET LR0 CR0 ; SET LR1 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR1 ; SET LR5 {{ cr.out_rows }} ; SET LR14 CR0 ;;
    INC LR14 128 ; SET LR8 CR0 ;;
    INC LR8 8 ;;
row:
    SET LR2 LR10 ; SET LR4 CR0 ; SET LR3 LR9 ;;
    SET LR12 LR14 ; BNE LR11 CR0 last_chunk ;;
    B gather ;;
last_chunk:
    SET LR12 CR0 ;;
    INC LR12 96 ;;
gather:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ;;
    INC LR3 1 ;;
    SUB LR13 LR3 LR9 ; INC LR4 1 ;;
    BNE LR13 LR8 gather ;;
    INC LR2 1 ; SET LR3 LR9 ;;
    BLT.S LR4 LR12 gather ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR6 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR7 ;;
    LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.a }} ;;
    LD.MULT R1 LR6 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR6 ;;
    LD.MULT R0 LR7 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR5 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BNE LR11 CR0 store_tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR11 1 ; INC LR10 16 ; INC LR1 1 ;;
    B row ;;
store_tail:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    SET LR11 CR0 ; INC LR1 1 ; INC LR9 8 ;;
    SUB LR10 LR10 LR14 ;;
    INC LR10 112 ;;
    SET LR13 CR0 ;;
    INC LR13 64 ;;
    BLT.S LR9 LR13 next_row ;;
    SET LR9 CR0 ; ADD LR10 LR10 {{ cr.in1_d3 }} ;;
next_row:
    BLT.S LR1 LR5 row ;;
    HALT ;;
