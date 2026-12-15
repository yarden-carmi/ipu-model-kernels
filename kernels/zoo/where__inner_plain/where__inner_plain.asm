    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR13 CR0 ;;
    SET LR14 CR0 ; INC LR13 8 ;;
    INC LR14 2 ;;
column:
    SET LR5 CR0 ; SET LR12 CR0 ;;
chunk:
    SET LR6 CR0 ; SET LR9 CR0 ; ADD LR7 LR2 LR12 ;;
    SET LR11 {{ lr.groups_first }} ; BEQ LR5 CR0 start_chunk ;;
    SET LR11 CR0 ;;
    INC LR11 {{ (out0_d1 + 7) // 8 - 16 }} ;;
start_chunk:
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
group:
    SET LR8 LR3 ; SET LR10 CR0 ;;
lane:
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR9 {{ cr.one_lane }}.L ;;
    INC LR8 8 ; INC LR9 1 ; INC LR10 1 ;;
    BLT.S LR10 LR13 lane ;;
    INC LR7 {{ in1_d3 }} ; INC LR6 1 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
    BLT.S LR6 LR11 group ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.work }} LR0 ;;
    SET LR7 CR0 ; SET LR8 LR1 ; SET LR9 CR0 ;;
    SET LR10 CR0 ;;
    INC LR10 128 ;;
    BLT.S LR8 LR10 mask_column_ready ;;
    SUB LR8 LR8 LR10 ; INC LR7 1 ;;
mask_column_ready:
    BEQ LR5 CR0 mask_full ;;
    INC LR7 128 ;;
    INC LR7 128 ;;
    SET LR11 CR0 ;;
    INC LR11 {{ (out0_d1 + 7) // 8 - 16 }} ;;
    ADD LR11 LR11 LR11 ;;
    ADD LR11 LR11 LR11 ;;
    ADD LR11 LR11 LR11 ;;
    B mask_start ;;
mask_full:
    SET LR11 LR10 ;;
mask_start:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {# The producer stores the predicate with columns along lanes. #}
mask_lane:
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    MULT.EE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR9 {{ cr.one_lane }}.L ;;
    INC LR7 2 ; INC LR9 1 ;;
    BLT.S LR9 LR11 mask_lane ;;
    SET LR6 CR0 ;;
    INC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR6 1 ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR6 ;;
    SET LR6 CR0 ;;
    INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.gain }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    INC LR6 1 ;;
    INC LR6 1 ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    DEC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR6 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    SET LR7 {{ cr.out_rows }} ;;
    LD.MULT R0 LR7 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    INC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR6 ;;
    DEC LR6 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR4 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR6 1 ;;
    INC LR6 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.work }} LR6 ;;
    DEC LR6 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    INC LR6 1 ;;
    LD.MULT R0 LR6 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BEQ LR5 CR0 store_full ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    B stored ;;
store_full:
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
stored:
    INC LR4 1 ; INC LR5 1 ; INC LR12 {{ 8 * in1_d3 }} ;;
    INC LR12 {{ 8 * in1_d3 }} ;;
    BLT.S LR5 LR14 chunk ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 LR13 next_column ;;
    SET LR3 CR0 ; INC LR2 1 ;;
next_column:
    SET LR11 CR0 ;;
    INC LR11 {{ out0_d2 }} ;;
    BLT.S LR1 LR11 column ;;
    HALT ;;
