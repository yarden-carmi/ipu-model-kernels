    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
outer:
    SET LR4 LR2 ; SET LR5 CR0 ;;
    INC LR4 1 ;;
inner:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.tail }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; ADD LR4 LR4 {{ cr.step }} ; INC LR2 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.inner }} inner ;;
    INC LR1 1 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.outer }} outer ;;
    HALT ;;
