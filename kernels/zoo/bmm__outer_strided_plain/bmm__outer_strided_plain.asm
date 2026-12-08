{# Walk feature rows of both inputs in place; broadcast one key lane. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
head:
    SET LR4 CR0 ;;
tile:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    ADD LR14 LR3 LR4 ;;
row:
    ADD LR8 LR1 LR4 ; ADD LR9 LR2 LR7 ; SET LR10 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR8 LR8 {{ cr.astride }} ; BEQ LR10 CR1 singleton ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.bstride }} ; DEC LR10 1 ;;
reduce:
    LD.MULT R0 LR9 {{ cr.in1 }} ; ADD LR8 LR8 {{ cr.astride }} ; BEQ LR10 CR1 last ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.bstride }} ; DEC LR10 1 ; B reduce ;;
last:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstride }} ; B store ;;
singleton:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.bstride }} ;;
store:
    SET LR10 LR4 ;;
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ; B stored ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR14 ;;
stored:
    ADD LR14 LR14 {{ cr.out_stride }} ; INC LR5 1 ; INC.MODP2 LR6 CR1 7 ;;
    BLT.S LR5 {{ cr.n }} row_next ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.tiles }} tile ;;
    DEC LR4 1 ;;
    SUB LR1 LR8 LR4 ; SUB LR2 LR9 LR7 ;;
    ADD LR3 LR3 {{ cr.tiles }} ; INC LR11 1 ; INC LR12 1 ;;
    BEQ LR11 {{ cr.b }} done ;;
    BLT.S LR12 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR15 ; ADD LR2 LR2 LR13 ; SUB LR14 LR14 LR4 ;;
    SUB LR14 LR14 LR3 ; SET LR12 CR0 ;;
    ADD LR3 LR14 {{ cr.tiles }} ; B head ;;
row_next:
    BNE LR6 CR0 row ;;
    INC LR7 1 ; B row ;;
done:
    HALT ;;
