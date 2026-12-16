{# out row 2r+g = [-in_row[32..63], in_row[0..31], -in_row[96..127], in_row[64..95]] of in row 4r+g (g = 0, 1) #}
    SET LR14 CR0 ; SET LR15 CR0 ;;
    LD.MULT R0 LR15 {{ cr.negA }} ; SET LR0 CR0 ; SET LR2 CR0 ;;
    LD.MULT R1 LR15 {{ cr.posB }} ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; INC LR1 1 ;;
    INC LR6 128 ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR8 32 ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR6 ; INC LR9 160 ; SET LR10 {{ cr.k480 }} ;;
    SET LR11 CR0 ; SET LR12 {{ cr.nit }} ;;
    INC LR11 96 ;;
loop:
    MULT.RC.VV LR8 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR0 4 ; INC LR3 1 ;;
    MULT.RC.VV LR10 R1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    MULT.RC.VV LR9 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 4 ; ADD LR4 LR2 CR1 ;;
    MULT.RC.VV LR11 R1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR6 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR2 2 ; BLT.S LR3 LR12 loop ;;
    HALT ;;
