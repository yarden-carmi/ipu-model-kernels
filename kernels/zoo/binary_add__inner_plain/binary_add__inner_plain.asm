    # Traverse output rows in N,W,C,H order, gathering each input column.
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ; SET LR12 CR0 ;;
    INC LR12 128 ;;
batch:
    SET LR5 LR14 ; SET LR9 CR0 ; SET LR2 CR0 ;;
width:
    SET LR6 LR5 ; SET LR10 CR0 ;;
channel:
    SET LR1 LR6 ; SET LR7 CR0 ; SET LR8 CR0 ;;
height:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR2 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.chunks }} ; INC LR7 1 ;;
    INC LR8 1 ; BEQ LR7 {{ cr.height }} store_tail ;;
    BNE LR8 LR12 height ;;
    LD.MULT R1 LR3 {{ cr.operand }} ;;
    MULT.VE LR12 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.one }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR8 CR0 ;;
    INC LR3 1 ; B height ;;
store_tail:
    LD.MULT R1 LR3 {{ cr.operand }} ;;
    MULT.VE LR12 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; SET LR6 LR1 ; INC LR10 1 ;;
    INC LR3 1 ;;
    BLT.S LR10 {{ cr.channels }} channel ;;
    INC LR9 1 ; INC LR2 1 ;;
    BEQ LR9 {{ cr.width }} next_batch ;;
    BNE LR2 LR12 width ;;
    SET LR2 CR0 ; INC LR5 1 ; B width ;;
next_batch:
    ADD LR14 LR14 {{ cr.batchstep }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.batches }} batch ;;
    HALT ;;
