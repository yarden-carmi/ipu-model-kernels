    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.zero }} LR0 ;;
top:
    LD.MULT R0 LR3 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ;;
    INC LR3 1 ;;
    BLT.S LR4 LR15 top ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
height:
    SET LR7 CR0 ; SET LR8 LR6 ;;
channel:
    SET LR9 CR0 ; SET LR10 LR8 ;;
chunk:
    BEQ LR9 CR0 first ;;
    SET LR11 LR10 ;;
    DEC LR11 1 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
    B jump_current ;;
first:
    LD.MULT.CYCLIC LR0 {{ cr.zero }} LR0 ;;
jump_current:
    BLT.S LR9 LR12 current ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    LD.MULT.CYCLIC LR0 {{ cr.zero }} LR11 ;;
    B choose ;;
current:
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR11 ;;
    INC LR10 1 ;;
choose:
    SET LR11 CR0 ;;
    INC LR11 127 ;;
    MULT.RC.VE LR11 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR3 {{ cr.step }} ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR9 1 ;;
    INC LR3 1 ;;
    BLT.S LR9 {{ cr.out_pitch }} chunk ;;
    ADD LR8 LR8 LR14 ; INC LR7 1 ;;
    BLT.S LR7 LR13 channel ;;
    ADD LR6 LR6 LR12 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.height }} height ;;
    SET LR4 CR0 ;;
bottom:
    LD.MULT R0 LR3 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ;;
    INC LR3 1 ;;
    BLT.S LR4 LR15 bottom ;;
    HALT ;;
