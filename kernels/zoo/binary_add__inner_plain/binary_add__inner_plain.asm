    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ;;
channel:
    SET LR6 CR0 ;;
repeat:
    SET LR7 LR1 ; SET LR8 CR0 ; LD.MULT R0 LR7 {{ cr.in2 }} ;;
copy:
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.in2 }} ; INC LR8 1 ; BLT.S LR8 LR11 copy ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR6 1 ; BLT.S LR6 LR13 repeat ;;
    ADD LR1 LR1 {{ cr.step }} ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 LR12 channel ;;
    HALT ;;
