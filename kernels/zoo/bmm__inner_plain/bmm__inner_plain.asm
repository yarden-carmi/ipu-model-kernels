{# Stream feature rows from both operands; A supplies the selected query lane. #}
{% macro mac(first) %}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    SET LR11 LR7 ; ADD LR9 LR3 LR10 ; SET LR12 {{ cr.k }} ;;
    BEQ LR12 LR14 fast_tile ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR15 CR0 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store_tile ;;
reduce:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC.MODP2 LR15 CR1 7 ; DEC LR12 1 ;;
    BNE LR15 CR0 have_a ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
have_a:
    {{ mac(false) }} ADD LR9 LR9 {{ cr.tiles }} ; BNE LR12 CR0 reduce ;;
    B store_tile ;;
fast_tile:
    SET LR15 CR0 ; SET LR2 CR0 ; SET LR12 CR0 ;;
    INC LR2 11 ; INC LR12 127 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ;;
fast_loop:
    INC LR15 1 ;;
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; BLT.S LR15 LR12 fast_loop ;;
    DEC LR2 1 ; INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    BEQ LR2 CR0 fast_tail ;;
    SET LR15 CR0 ;;
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; B fast_loop ;;
fast_tail:
    SET LR12 CR0 ; SET LR15 CR0 ;;
    INC LR12 91 ;;
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ;;
fast_tail_loop:
    INC LR15 1 ;;
    BLT.S LR15 LR12 fast_tail_more ;;
    {{ mac(false) }} B store_tile ;;
fast_tail_more:
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; B fast_tail_loop ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR8 1 ;;
    BLT.S LR8 {{ cr.m }} next_row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    ADD LR1 LR1 {{ cr.astep }} ; ADD LR3 LR3 {{ cr.bstep }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    SET LR6 CR0 ; B head ;;
next_row:
    ADD LR7 LR7 {{ cr.arows }} ; B row ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
