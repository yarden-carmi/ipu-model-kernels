    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR3 ;;
    LD.LUT 1 {{ cr.lut_exp2 }} LR3 ; INC LR3 1 ;;
    LD.LUT 2 {{ cr.lut_exp2 }} LR3 ; INC LR3 1 ;;
    LD.LUT 3 {{ cr.lut_exp2 }} LR3 ; INC LR3 1 ;;
    LD.LUT 4 {{ cr.lut_exp2 }} LR3 ; INC LR3 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; SET LR5 CR1 ;;
    SET LR3 CR0 ;;
    LD.LUT 0 {{ cr.lut_rsqrt }} LR3 ;;
    LD.LUT 1 {{ cr.lut_rsqrt }} LR3 ; INC LR3 1 ;;
    LD.LUT 2 {{ cr.lut_rsqrt }} LR3 ; INC LR3 1 ;;
    LD.LUT 3 {{ cr.lut_rsqrt }} LR3 ; INC LR3 1 ;;
    LD.LUT 4 {{ cr.lut_rsqrt }} LR3 ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
scale_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ; BLT.S LR5 {{ cr.thirty_two }} scale_loop ;;
    ACTIVATE.QUANTIZE rsqrt {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ; DEC LR1 1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    BGE.S LR2 {{ cr.last }} last ;;
loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; BLT.S LR2 {{ cr.penultimate }} loop ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    HALT ;;
