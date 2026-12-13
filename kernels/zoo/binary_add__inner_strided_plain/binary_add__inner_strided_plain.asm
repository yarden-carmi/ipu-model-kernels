    SET LR1 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR11 128 ;;
batch:
    SET LR7 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
row:
    ADD LR4 LR9 LR8 ; SET LR5 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR6 CR0 ; SET LR13 CR0 ;;
    DEC LR13 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{ cr.in1 }} ;;
elem:
    MULT.EE LR2 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR13 {{ cr.one }}.L ; INC LR13 1 ; INC LR5 1 ; INC LR6 1 ; BEQ LR5 {{ cr.penultimate }} last_chunk ;;
    ADD LR4 LR4 {{ cr.blocks }} ; SET LR12 LR1 ; LD.MULT R0 LR4 {{ cr.in1 }} ; BLT.S LR6 LR11 elem ;;
store_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR1 1 ; BEQ LR0 CR0 chunk ;;
last_chunk:
    SET LR12 LR1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR1 1 ; INC LR7 1 ; INC LR2 1 ;;
    BEQ LR7 {{ cr.rows }} next_batch ;;
    BLT.S LR2 LR11 row ;;
    SET LR2 CR0 ; INC LR8 1 ; BEQ LR0 CR0 row ;;
next_batch:
    ADD LR9 LR9 {{ cr.step }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.outer }} batch ;;
    HALT ;;
