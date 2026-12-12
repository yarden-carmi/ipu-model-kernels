    SET LR2 CR0 ; SET LR3 {{ cr.plane_stride }} ; SET LR6 CR0 ;;
    SET LR7 CR0 ;;
channel:
    SET LR1 LR6 ; SET LR5 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in2 }} ;;
copy:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; INC LR1 2 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ;;
    INC LR3 1 ; INC LR5 1 ; LD.MULT R0 LR1 {{ cr.in2 }} ; BLT.S LR5 {{ cr.copy_end }} copy ;;
    SET LR1 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ADD LR2 LR2 {{ cr.plane_stride }} ; ADD LR3 LR3 {{ cr.plane_stride }} ; INC LR6 1 ;;
    INC LR7 {{ in1_d3 }} ;;
    INC LR2 1 ; INC LR3 1 ; BLT.S LR6 {{ cr.channel_end }} channel ;;
    HALT ;;
