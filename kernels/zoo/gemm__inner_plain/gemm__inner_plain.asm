{# out row b (128 lanes = n in block b) = in1 row b + sum over chunks c, j of in0 row c [j] * w row (b*chunks + c)*128 + j.
   fold() stores w so that each row holds the 128 n-lanes of one k. LD and MULT read LR operands after the same word's INC. #}
    SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR7 {{ cr.nb }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.w }} LR0 ;;
bl:
    SET LR4 CR0 ; SET LR5 {{ cr.chunks }} ;;
    LD.MULT R0 LR6 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
chl:
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR3 CR0 ; DEC LR5 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.w }} LR0 ; INC LR2 1 ; INC LR4 1 ;;
il:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; LD.MULT.CYCLIC LR2 {{ cr.w }} LR0 ; INC LR2 1 ; BLT.S LR3 {{ cr.last }} il ;;
    BNE LR5 CR0 chl ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    INC LR6 1 ; DEC LR7 1 ;;
    BNE LR7 CR0 bl ;;
    HALT ;;
