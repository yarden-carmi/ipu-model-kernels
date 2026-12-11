{# Stream each packed 64-token half; the second half is shifted into
   the upper output lanes in the product itself. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 {{ cr.k }} ;;
    ADD LR9 LR9 LR10 ; SET LR15 LR2 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    BLT.S LR10 {{ cr.doubletiles }} first_double ;;
first_single:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR6 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.bstep }} ; DEC LR12 1 ; BEQ LR12 CR1 store ;;
    B advance_single ;;
single:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR6 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstep }} ; DEC LR12 1 ; BEQ LR12 CR1 store ;;
advance_single:
    INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 single ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ; B single ;;
first_double:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 1 ; INC LR0 128 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; DEC LR9 1 ; DEC LR0 128 ;;
    MULT.RC.VE LR0 LR15 0 LR6 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR0 64 ;;
    MULT.RC.VE LR0 LR15 0 LR6 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstep }} ; DEC LR12 1 ; DEC LR0 64 ; BEQ LR12 CR1 store ;;
    B advance_double ;;
double:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 1 ; INC LR0 128 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; DEC LR9 1 ; DEC LR0 128 ;;
    MULT.RC.VE LR0 LR15 0 LR6 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR0 64 ;;
    MULT.RC.VE LR0 LR15 0 LR6 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.bstep }} ; DEC LR12 1 ; DEC LR0 64 ; BEQ LR12 CR1 store ;;
advance_double:
    INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 double ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ; B double ;;
store:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 {{ cr.m }} row ;;
    BEQ LR4 {{ cr.totalout }} done ;;
    SUB LR3 LR9 LR10 ; INC LR5 1 ; ADD LR2 LR2 {{ cr.k }} ;;
    SUB LR3 LR3 LR10 ;;
    INC LR3 2 ;;
normalize:
    SET LR11 CR0 ;;
    INC LR11 128 ;;
    BLT.S LR2 LR11 normalized ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B normalize ;;
normalized:
    BLT.S LR5 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR5 CR0 ;;
    SET LR2 CR0 ; B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
