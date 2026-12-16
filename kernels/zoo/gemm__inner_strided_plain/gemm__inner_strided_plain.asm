{# Output channels on the lanes: one tile of 128 channels at a time. Each word
   multiplies the weight row of one k (R_CYCLIC slot 0) by the scalar x[k] (a lane
   of R0: row k // in0_d3, lane k % in0_d3) and accumulates. Load and MULT/ACC/LD
   operands read LRs after the word's own LR writes, so every pointer starts one
   step before its first use. Each tile's first row is its bias, multiplied by 1.0. #}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 {{ cr.tiles }} ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
tile:
    SET LR5 CR0 ; SET LR6 {{ cr.rows }} ;;
    DEC LR5 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
row:
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
kloop:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.lastm }} kloop ;;
    DEC LR6 1 ;;
    BNE LR6 CR0 row ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 last_tile ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    HALT ;;
