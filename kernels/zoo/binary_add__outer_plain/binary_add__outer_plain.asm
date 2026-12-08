    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR13 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
batch:
    SET LR3 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
channel:
    ADD LR1 LR13 LR14 ; SET LR4 CR0 ; SET LR7 CR0 ;;
height:
    SET LR5 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
tile:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
element:
    MULT.EE LR3 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR1 LR1 {{ cr.chunks }} ; INC LR5 1 ; INC LR12 1 ;;
    BEQ LR5 {{ cr.width }} last_tile ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADDBI LRD10 1 ; BLT.S LR12 {{ cr.lanes }} element ;;
full_tile:
    LD.MULT R1 LR7 {{ cr.operand }} ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    MULT.VE LR12 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR7 1 ; B tile ;;
last_tile:
    LD.MULT R1 LR7 {{ cr.operand }} ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    MULT.VE LR12 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR7 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.height }} height ;;
    INC LR3 1 ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.channels }} more_channel ;;
    SUB LR13 LR1 LR14 ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.batches }} batch ;;
    HALT ;;
more_channel:
    BLT.S LR3 {{ cr.lanes }} channel ;;
    SET LR3 CR0 ; INC LR14 1 ; B channel ;;
