{# out row 2r+g = [-in_row[32..63], in_row[0..31], -in_row[96..127], in_row[64..95]] of in row 4r+g (g = 0, 1) #}
{# d3=128: out row = [-in[64..127], in[0..63]] built from two rotations (rc 64 and 448) with masks (negA, posB) #}
    SET LR14 CR0 ; SET LR15 CR0 ;;
    LD.MULT R0 LR15 {{ cr.negA }} ; SET LR0 CR0 ; SET LR2 CR0 ;;
    LD.MULT R1 LR15 {{ cr.posB }} ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ; INC LR1 1 ;;
    INC LR6 128 ; SET LR4 CR0 ;;
    INC LR4 1 ; SET LR8 {{ cr.rc8 }} ;;
    SET LR9 {{ cr.rc9 }} ; SET LR11 {{ cr.rc11 }} ;;
    SET LR10 {{ cr.rc10 }} ;;
    SET LR12 {{ cr.nit }} ;;
loop:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR14 ; INC LR3 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR6 ;;
    MULT.RC.VV LR8 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR10 R1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    MULT.RC.VV LR9 R0 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR11 R1 0 LR15 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; ADD LR0 LR0 {{ cr.istep }} ; ADD LR1 LR1 {{ cr.istep }} ;;
    INC LR2 2 ; INC LR4 2 ; BLT.S LR3 LR12 loop ;;
    HALT ;;
