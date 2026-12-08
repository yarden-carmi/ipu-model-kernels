{# A is feature-major with 64 query positions packed per row. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ; SET LR15 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.tiles }} ; ADD LR11 LR11 {{ cr.arows }} ; DEC LR12 1 ;;
reduce:
    BEQ LR12 CR0 store_tile ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.tiles }} ; ADD LR11 LR11 {{ cr.arows }} ; DEC LR12 1 ; B reduce ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR8 1 ; INC LR4 1 ; INC LR15 1 ;;
    SET LR11 CR0 ;;
    INC LR11 64 ;;
    BLT.S LR15 LR11 row_check ;;
    SET LR15 CR0 ; INC LR7 1 ;;
row_check:
    BLT.S LR8 {{ cr.m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    SUB LR3 LR9 LR10 ; INC LR6 1 ;;
    INC LR3 1 ; ADD LR1 LR1 LR14 ; BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR3 LR3 LR13 ; SET LR6 CR0 ; SET LR1 CR0 ; B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
