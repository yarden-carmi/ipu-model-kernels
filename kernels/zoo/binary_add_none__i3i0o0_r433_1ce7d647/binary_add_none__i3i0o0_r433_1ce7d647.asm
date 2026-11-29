    SET LR3 {{ cr.indices }} ; SET LR5 {{ cr.indices }} ; INC LR13 128 ;;
position:
    SET LR6 LR9 ; SET LR11 CR0 ;;
channel:
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 4 ; LD.MULT R1 LR7 {{ cr.in1 }} ;;
    MULT.VE LR13 CR1 0 LR0 {{ cr.tail }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ADD LR6 LR6 {{ cr.spatial_rows }} ; INC LR11 1 ; SET LR8 LR7 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR7 1 ; BLT.S LR11 {{ cr.channels }} channel ;;
    ADD LR3 LR3 {{ cr.step }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.group }} position ;;
    SET LR10 CR0 ; SET LR3 {{ cr.indices }} ; INC LR9 1 ;;
    BLT.S LR7 {{ cr.total }} position ;;
    HALT ;;
