{# Process each output channel and spatial row, reading producer rows in place. #}
    SET LR0 CR0 ;;
    SET LR10 CR0 ;;
    SET LR14 CR0 ;;
    DEC LR10 1 ;;
    SET LR1 LR2 ;;
batch:
    SET LR6 {{ cr.channels }} ;;
    SET LR15 CR0 ;;
channel:
    SET LR13 CR0 ;;
    SET LR11 {{ cr.height }} ;;
row:
    SET LR12 {{ cr.pitch }} ;;
spatial:
    SET LR7 LR15 ;;
    DEC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR4 LR14 LR13 ;;
    SET LR5 {{ cr.blocks }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
block:
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ;;
    LD.MULT R1 LR7 {{ cr.w }} ; INC LR7 1 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    DEC LR3 1 ; INC LR8 127 ; SET LR9 CR0 ; BEQ LR5 CR1 last_block ;;
    INC LR9 128 ;;
    B reduce ;;
last_block:
    INC LR9 {{ (k - 1) % 128 + 1 }} ;;
reduce:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ; DEC LR9 1 ; BEQ LR9 CR1 block_done ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; B reduce ;;
block_done:
    DEC LR5 1 ; BEQ LR5 CR1 reduce_done ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.pitch }} ; B block ;;
reduce_done:
    BNE LR12 CR1 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ; B stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; INC LR10 1 ;;
stored:
    INC LR13 1 ;;
    DEC LR12 1 ; BNE LR12 CR1 spatial ;;
    ADD LR13 LR13 {{ cr.row_skip }} ;;
    DEC LR11 1 ; BNE LR11 CR1 row ;;
    ADD LR15 LR15 {{ cr.weight_step }} ;;
    DEC LR6 1 ; BNE LR6 CR1 channel ;;
    ADD LR14 LR14 {{ cr.batch }} ;;
    DEC LR1 1 ; BNE LR1 CR1 batch ;;
    HALT ;;
