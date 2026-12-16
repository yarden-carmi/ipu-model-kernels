{% macro mac(first) %}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{% endmacro %}
{% macro store(half, extra='') %}
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ extra }} ;;
{% endmacro %}
{% macro fast_store(half, extra='') %}
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 {{ cr.scale }} 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {{ extra }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; BEQ {{ cr.s0_k }} LR10 fast_head ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 {{ cr.s0_k }} ;;
    SET LR15 LR2 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store_tile ;;
advance:
    INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 inner ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
inner:
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(false) }} ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BNE LR12 CR0 advance ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    {{ store('H') }}
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 {{ cr.s0_m }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.s0_b }} done ;;
    SUB LR3 LR9 LR10 ; INC LR6 1 ; ADD LR2 LR2 {{ cr.s0_k }} ;;
    INC LR3 1 ;;
    SET LR11 CR0 ; INC LR11 128 ;;
normalize:
    BLT.S LR2 LR11 normalized ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B normalize ;;
normalized:
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; B head ;;
full:
    {{ store('L') }}
    INC LR4 1 ; B tile ;;
fast_head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
fast_row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR10 CR1 ;;
fast_tile:
    ADD LR9 LR3 LR10 ; SET LR15 LR2 ; SET LR12 {{ cr.s0_k }} ;;
    DEC LR9 1 ; DEC LR12 4 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    {{ mac(true) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ;;
fast_reduce:
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ;;
    {{ mac(false) }} LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }} ; INC LR15 1 ; DEC LR12 2 ; BGT.S LR12 CR1 fast_reduce ;;
    {{ mac(false) }} ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.tmp }} LR0 ; INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; BLT.S LR10 {{ cr.tiles }} fast_more ;;
    {{ fast_store('H', '; ADD LR7 LR7 ' ~ cr.arows ~ ' ; INC LR8 1') }}
    INC LR4 1 ;;
    BLT.S LR8 {{ cr.s0_m }} fast_row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.s0_b }} done ;;
    SUB LR3 LR9 LR10 ; INC LR6 1 ; ADD LR2 LR2 {{ cr.s0_k }} ;;
    INC LR3 1 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
fast_normalize:
    BLT.S LR2 LR11 fast_normalized ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B fast_normalize ;;
fast_normalized:
    BLT.S LR6 {{ cr.out0_d1 }} fast_head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; B fast_head ;;
fast_more:
    {{ fast_store('L', '; INC LR10 1') }}
    INC LR4 1 ; B fast_tile ;;
done:
    HALT ;;
