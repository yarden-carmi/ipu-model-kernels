{# Walk feature rows of both inputs in place; broadcast one key lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ;;
head:
    SET LR4 CR0 ;;
tile:
    SET LR5 CR0 ; SET LR7 CR0 ;;
    ADD LR14 LR3 LR4 ;;
row:
    ADD LR8 LR1 LR4 ; ADD LR9 LR2 LR7 ; SET LR10 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR13 ; SET LR6 LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR8 LR8 {{ cr.astride }} ; BEQ LR10 CR1 singleton ;;
    MULT.RC.VE LR13 LR6 0 LR13 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR10 1 ; B advance ;;
reduce:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR13 ; BEQ LR10 CR1 last ;;
    MULT.RC.VE LR13 LR6 0 LR13 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.astride }} ; DEC LR10 1 ;;
advance:
    INC.MODP2 LR6 CR1 7 ;;
    BNE LR6 CR0 reduce ;;
    INC LR9 1 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; B reduce ;;
last:
    MULT.RC.VE LR13 LR6 0 LR13 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR8 LR8 {{ cr.astride }} ; B store ;;
singleton:
    MULT.RC.VE LR13 LR6 0 LR13 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    SET LR10 LR4 ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; B stored ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
stored:
    ADD LR14 LR14 {{ cr.out_stride }} ; INC LR5 1 ; ADD LR7 LR7 {{ cr.bstride }} ;;
    BLT.S LR5 {{ cr.n }} row_next ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.tiles }} tile ;;
    DEC LR4 1 ;;
    SUB LR1 LR8 LR4 ; ADD LR0 LR0 {{ cr.k }} ;;
normalize:
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR0 LR6 normalized ;;
    DEC LR0 128 ; INC LR2 1 ; B normalize ;;
normalized:
    ADD LR3 LR3 {{ cr.tiles }} ; INC LR11 1 ; INC LR12 1 ;;
    BEQ LR11 {{ cr.b }} done ;;
    BLT.S LR12 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR15 ; SET LR2 CR0 ; SET LR0 CR0 ;;
    SUB LR14 LR14 LR4 ;;
    SUB LR14 LR14 LR3 ; SET LR12 CR0 ;;
    ADD LR3 LR14 {{ cr.tiles }} ; B head ;;
row_next:
    B row ;;
done:
    HALT ;;
