    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
    LD.MULT R0 LR15 {{cr.a}} ;;
top:
    MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{cr.border}} top ;;
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR7 CR0 ;;
outer:
    LD.MULT R0 LR15 {{cr.a}} ;;
    MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; SET LR5 LR3 ; SET LR6 CR0 ;;
inner:
    LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ;;
    MULT.RC.VE LR7 {{cr.gain}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB.FIRST ; SET LR14 LR15 ;;
    ACTIVATE.QUANTIZE relu6 {{cr.full}}.L {{cr.qf_in0}}.L {{cr.gate}} LR0 ;;
    INC LR14 1 ; LD.MULT R0 LR14 {{cr.a}} ;;
    MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR0 {{cr.gate}} ; SET LR14 CR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.SUB ; INC LR14 1 ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_in0}}.L {{cr.gate}} LR14 ; LD.MULT R0 LR4 {{cr.step}} ;;
    LD.MULT.CYCLIC LR0 {{cr.gate}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{cr.a}} ;;
    LD.MULT.CYCLIC LR14 {{cr.gate}} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; ADD LR5 LR5 {{cr.stride}} ; INC LR1 1 ; INC LR4 1 ;;
    INC LR6 1 ; BLT.S LR6 {{cr.width}} inner ;;
    LD.MULT R0 LR15 {{cr.a}} ;;
    MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; ADD LR7 LR7 LR12 ;;
    BLT.S LR7 LR13 skip_row ;;
    SET LR7 CR0 ; INC LR3 1 ;;
skip_row:
    INC LR2 1 ; BLT.S LR2 {{cr.height}} outer ;;
    SET LR2 CR0 ;;
bottom:
    MULT.EE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{cr.border}} bottom ;;
    HALT ;;
