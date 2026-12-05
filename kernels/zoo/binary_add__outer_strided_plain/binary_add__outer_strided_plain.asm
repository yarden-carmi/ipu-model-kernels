    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR14 CR0 ; INC LR13 128 ;;
batch:
    SET LR5 CR0 ; SET LR7 LR14 ; SET LR4 CR0 ;;
    SET LR1 LR7 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
pixel:
    SET LR3 CR0 ; SET LR12 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
channel:
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD10 LRD8 7 ; INC LR3 1 ; INC LR4 1 ;;
    ADDBI LRD8 1 ; INC LR12 1 ;;
    BLT.S LR4 LR13 not_full ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ;;
    MULT.VE LR13 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; SET LR4 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR2 1 ;;
not_full:
    BLT.S LR3 {{ cr.channels }} more_channels ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.pixels }} next_pixel ;;
    BEQ LR4 CR0 batch_end ;;
    LD.MULT R1 LR2 {{ cr.in1 }} ;;
    MULT.VE LR13 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
batch_end:
    ADD LR14 LR14 {{ cr.chunks }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.batches }} batch ;;
    HALT ;;
more_channels:
    BLT.S LR12 LR13 channel ;;
    SET LR12 CR0 ; INC LR1 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    BLT.S LR0 CR1 channel ;;
next_pixel:
    ADD LR7 LR7 {{ cr.pixelstep }} ;;
    SET LR1 LR7 ;;
    BLT.S LR0 CR1 pixel ;;
