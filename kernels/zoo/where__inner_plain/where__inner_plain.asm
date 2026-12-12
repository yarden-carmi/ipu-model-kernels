    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ; SET LR7 CR1 ;;
    SET LR10 {{ cr.rows }} ; SET LR9 CR0 ;;
row:
    SET LR4 CR0 ; SET LR5 LR13 ; INC LR6 1 ;;
    BEQ LR6 LR12 gather_init ;;
    SET LR5 LR15 ;;
gather_init:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
gather:
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.EE LR3 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ;;
    INC LR3 1 ; INC LR4 1 ; INC LR9 1 ;;
    BNE LR9 LR14 checkrow ;;
    SET LR9 CR0 ; SET LR3 CR0 ; INC LR2 1 ;;
    BEQ CR0 CR0 nowrap ;;
checkrow:
    BNE LR3 LR15 nowrap ;;
    SET LR3 CR0 ; INC LR2 1 ;;
nowrap:
    BLT.S LR4 LR5 gather ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.gather }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR10 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR10 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ; LD.MULT R0 LR0 {{ cr.gate }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR7 ;;
    LD.MULT.CYCLIC LR7 {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.gather }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR1 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
    BNE LR6 LR12 next ;;
    SET LR6 CR0 ;;
next:
    BLT.S LR1 {{ cr.rows }} row ;;
    HALT ;;
