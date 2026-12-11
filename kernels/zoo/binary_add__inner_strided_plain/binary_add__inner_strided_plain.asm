    SET LR0 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ;;
batch:
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR11 LR9 ;;
    SET LR5 CR0 ;;
pixel:
    SET LR1 LR10 ; SET LR2 LR11 ; SET LR3 LR12 ;;
    SET LR6 CR0 ; SET LR4 LR14 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
channel:
    MULT.EE LR2 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; LD.MULT R1 LR3 {{ cr.in1 }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM LR5 {{ cr.one }}.L ; ADD LR1 LR1 {{ cr.height }} ; INC LR6 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR5 1 ; INC LR4 1 ;;
    BNE LR5 LR14 not_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR5 CR0 ;;
    INC LR7 1 ;;
not_full:
    BNE LR4 LR15 not_block ;;
    SET LR4 LR14 ; INC LR3 1 ;;
not_block:
    BLT.S LR6 {{ cr.channels }} channel ;;
    ADD LR12 LR12 {{ cr.blocks }} ; INC LR8 1 ; ADD LR11 LR11 {{ cr.batches }} ;;
    BLT.S LR11 {{ cr.width }} no_wrap ;;
    SUB LR11 LR11 {{ cr.width }} ; INC LR10 1 ;;
no_wrap:
    BLT.S LR8 {{ cr.pixel_count }} pixel ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.batches }} batch ;;
    HALT ;;
