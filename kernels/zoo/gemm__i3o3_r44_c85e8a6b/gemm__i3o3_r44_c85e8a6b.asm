    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR10 {{ cr.n }} ; DEC LR5 1 ; DEC LR9 1 ;;
    SET LR6 CR0 ;;
    INC LR6 2 ;;
channel:
    SET LR11 {{ cr.blocks }} ; SET LR8 CR0 ;;
block:
    SET LR4 LR9 ; SUB LR2 LR8 {{ cr.blocks }} ; SET LR7 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BEQ LR7 CR1 last_k ;;
loop_k:
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.blocks }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR7 1 ; BNE LR7 LR6 loop_k ;;
last_k:
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.blocks }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    BEQ LR11 CR1 last_block ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.rowds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ; DEC LR11 1 ; B block ;;
last_block:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tailds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR9 LR9 {{ cr.wstride }} ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    HALT ;;
