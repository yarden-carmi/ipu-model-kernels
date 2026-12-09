// Gather one input column into each output row, adding the prearranged constant.
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ; INC LR13 64 ; INC LR14 128 ;;
batch:
    SET LR6 CR0 ; SET LR7 CR0 ;;
column:
    SET LR8 LR4 ; SET LR10 CR0 ;;
block:
    LD.MULT R1 LR1 {{ cr.in1 }} ; SET LR11 CR0 ; SET LR12 LR14 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
lane:
    MULT.EE LR7 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.scalar }}.L ;;
    MULT.EE LR12 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR11 {{ cr.scalar }}.L ; ADD LR8 LR8 {{ cr.input_blocks }} ; INC LR10 1 ;;
    INC LR11 1 ; INC LR12 1 ; BEQ LR10 {{ cr.out0_d1 }} store_tail ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; BLT.S LR11 LR13 lane ;;
    SET LR2 LR1 ; INC LR1 1 ; SET LR12 CR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; B block ;;
store_tail:
    SET LR2 LR1 ; INC LR1 1 ; SET LR12 CR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR7 LR14 next_column ;;
    SET LR7 CR0 ; INC LR4 1 ;;
next_column:
    BLT.S LR6 {{ cr.out0_d2 }} column ;;
    ADD LR5 LR5 {{ cr.input_batch }} ; SET LR4 LR5 ; INC LR3 1 ;;
    BLT.S LR3 {{ cr.out0_d0 }} batch ;;
    HALT ;;
