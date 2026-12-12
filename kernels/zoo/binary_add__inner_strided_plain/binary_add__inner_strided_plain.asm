    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
channel:
    SET LR4 CR0 ; ADD LR5 LR3 {{ cr.offset }} ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    DEC LR5 1 ;;
copy:
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR5 1 ; INC LR4 1 ; INC LR1 2 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; LD.MULT R0 LR1 {{ cr.in2 }} ; INC LR3 1 ; BLT.S LR4 {{ cr.length }} copy ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR3 1 ;;
    INC LR5 1 ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR2 1 ; INC LR3 1 ;;
    SET LR1 LR2 ; ADD LR3 LR3 {{ cr.offset }} ; BLT.S LR2 {{ cr.channels }} channel ;;
    HALT ;;
