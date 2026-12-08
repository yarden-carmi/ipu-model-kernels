{% macro mac(first) %}MULT.RC.VE LR0 LR11 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR11 LR2 {{ cr.k }} ; SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR12 LR11 general_tile ;;
    SET LR11 LR2 ; ADD LR9 LR3 LR10 ; SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store_tile ;;
fast_reduce:
    INC LR11 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(false) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BNE LR12 CR0 fast_reduce ;;
    B store_tile ;;
general_tile:
    SET LR15 LR7 ; SET LR11 LR2 ; ADD LR9 LR3 LR10 ;;
    SET LR12 {{ cr.k }} ;;
    LD.MULT R0 LR15 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store_tile ;;
reduce:
    INC.MODP2 LR11 CR1 7 ;;
    BNE LR11 CR0 loaded ;;
    INC LR15 1 ; LD.MULT R0 LR15 {{ cr.in0 }} ;;
loaded:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(false) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BNE LR12 CR0 reduce ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR8 1 ; ADD LR7 LR7 {{ cr.arows }} ;;
    BLT.S LR8 {{ cr.m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR2 LR2 {{ cr.astep }} ; ADD LR3 LR3 {{ cr.bstep }} ; INC LR6 1 ;;
    SET LR11 CR0 ;;
    INC LR11 128 ;;
head_carry:
    BLT.S LR2 LR11 head_ready ;;
    DEC LR2 128 ; INC LR1 1 ; B head_carry ;;
head_ready:
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
