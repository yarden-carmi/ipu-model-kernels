    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR10 {{ cr.rows }} ;;
    DEC LR1 1 ; DEC LR10 1 ;;
row:
    SET LR8 CR0 ; SET LR9 {{ cr.tiles }} ;;
    DEC LR8 1 ; DEC LR9 1 ;;
tile:
    SET LR5 LR2 ; SET LR6 LR3 ; SET LR7 LR4 ;;
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ; SET LR11 {{ cr.blocks }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
block:
    LD.MULT R0 LR5 {{ cr.in0 }} ; SET LR12 LR6 ; ADD LR13 LR6 {{ cr.sixtyfour }} ;;
    DEC LR12 1 ; DEC LR13 2 ;;
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
inner:
    MULT.RC.VE LR0 LR12 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR12 1 ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ; BLT.S LR12 LR13 inner ;;
    DEC LR8 1 ; INC LR7 1 ; DEC LR11 1 ;;
    BEQ LR7 {{ cr.items }} head_end ;;
    BEQ LR6 CR0 low_end ;;
    SET LR6 CR0 ; INC LR5 1 ; B next_block ;;
low_end:
    SET LR6 {{ cr.sixtyfour }} ; B next_block ;;
head_end:
    SET LR7 CR0 ; SET LR6 CR0 ; INC LR5 1 ;;
next_block:
    BNE LR11 CR0 block ;;
    DEC LR9 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; BNE LR9 CR0 tile ;;
    SET LR2 LR5 ; SET LR3 LR6 ; SET LR4 LR7 ;;
    DEC LR10 1 ; BNE LR10 CR0 row ;;
    HALT ;;
