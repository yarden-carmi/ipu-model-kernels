    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR14 {{ cr.src_init }} ; SET LR10 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR10 ;;
    INC LR10 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR10 ;;
    MULT.VE LR4 CR0 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR10 CR1 ;;
    INC LR10 2 ;;
    ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR10 ;;
channel:
    SET LR6 LR5 ; SET LR7 CR0 ;;
row:
    MULT.VE LR4 CR0 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    SET LR0 CR0 ; SET LR1 LR14 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.dst_init }} ; SET LR8 CR0 ;;
pixel:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR4 CR1 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 4 ;;
    ADDBI LRD2 2 ; ADD LR6 LR6 {{ lr.chunks }} ; INC LR8 1 ;;
    BLT.S LR8 {{ lr.width }} pixel ;;
    SET LR10 CR0 ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.gain_nx }} 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.VE LR4 {{ cr.gain_nx }} 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.MAX ;;
    SET LR10 CR1 ;;
    INC LR10 2 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.threshold_nx }} 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    SET LR10 CR1 ;;
    ACTIVATE.QUANTIZE relu6 CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
    MULT.VE LR4 {{ cr.sixth_nx }} 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    INC LR10 1 ;;
    ACTIVATE.QUANTIZE identity CR15.L {{ cr.qf_in0 }}.L {{ cr.temp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.temp }} ;;
    SET LR10 CR0 ;;
    LD.MULT.CYCLIC LR10 {{ cr.temp }} LR4 ;;
    MULT.RC.VV LR4 R0 0 LR4 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ;;
    INC LR9 1 ; INC LR7 1 ;;
    BLT.S LR7 {{ lr.height }} row ;;
    SET LR0 CR0 ; SET LR1 LR14 ;;
    ADDBI LRD0 4 ;;
    SET LR14 LR1 ; INC LR8 1 ;;
    BLT.S LR14 {{ cr.src_init }} wrap ;;
    BEQ CR0 CR0 next ;;
wrap:
    SET LR14 {{ cr.src_init }} ; INC LR5 1 ;;
next:
    BLT.S LR9 {{ lr.channels_count }} channel ;;
    HALT ;;
