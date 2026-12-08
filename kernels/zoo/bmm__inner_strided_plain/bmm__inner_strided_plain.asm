    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.b }} ; SET LR6 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
pack_head:
    SET LR4 LR1 ; SET LR5 {{ cr.n }} ;;
pack_row:
    LD.MULT.CYCLIC LR4 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;
    ACTIVATE.QUANTIZE identity {{ cr.dsfull }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR6 ;;
    INC LR6 1 ; ADD LR4 LR4 {{ cr.arows }} ; DEC LR5 1 ; BNE LR5 CR1 pack_row ;;
    ADD LR2 LR2 {{ cr.k }} ; DEC LR3 1 ; BEQ LR3 CR1 pack_done ;;
    BLT.S LR2 LR14 pack_head ;;
    DEC LR2 128 ; INC LR1 1 ; B pack_head ;;
pack_done:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
direct_head:
    SET LR7 LR1 ; SET LR8 LR10 ;;
direct_row:
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; SET LR9 LR3 ; SET LR11 {{ cr.n }} ;;
direct_tile:
    SET LR12 LR11 ; SET LR13 CR0 ;;
    BLT.S LR11 LR14 direct_ready ;;
    SET LR12 LR14 ;;
direct_ready:
    LD.MULT R0 LR9 {{ cr.packed }} ; DEC LR13 1 ; SET LR15 CR1 ;;
    INC LR15 1 ; BEQ LR12 CR1 direct_last ;;
direct_dot:
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.dsfull }}.L ; INC LR9 1 ; INC LR13 1 ; DEC LR12 1 ; LD.MULT R0 LR9 {{ cr.packed }} ; BNE LR12 LR15 direct_dot ;;
direct_last:
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR13 {{ cr.dsfull }}.L ; INC LR9 1 ; INC LR13 1 ;;
direct_store:
    BLT.S LR14 LR11 direct_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; DEC LR8 1 ;;
    INC LR4 1 ; ADD LR7 LR7 {{ cr.tiles }}.H ; BNE LR8 CR0 direct_row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} direct_done ;;
    ADD LR3 LR3 {{ cr.n }} ; ADD LR2 LR2 {{ cr.k }} ;;
    BLT.S LR2 LR14 direct_head ;;
    DEC LR2 128 ; INC LR1 1 ; B direct_head ;;
direct_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.storefull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; DEC LR11 128 ;;
    INC LR4 1 ; B direct_tile ;;
direct_done:
    HALT ;;
{% macro block(first, check) %}
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    {% for i in range(16) %}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first and i == 0 else '' }} ; ADD LR9 LR9 {{ cr.tiles }} ; {% if i > 0 %}INC.MODP2 LR15 CR1 7 ; {% endif %}{% if i < 15 %}LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; {% endif %};;
    {% endfor %}
    INC.MODP2 LR15 CR1 7 ; DEC LR12 16 ; BNE LR15 CR0 {{ check }} ;;
    INC LR11 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR12 CR0 ;;
    SET LR15 LR2 ; INC LR12 64 ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    BEQ {{ cr.k }} LR12 fast64 ;;
    SET LR12 {{ cr.k }} ;;
    BNE CR0 CR0 generic ;;
    {{ block(true, 'first_check') }}
first_check:
    BEQ LR12 CR0 store_tile ;;
more_blocks:
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    {{ block(false, 'block_check') }}
block_check:
    BNE LR12 CR0 more_blocks ;;
    B store_tile ;;
generic:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 store_tile ;;
inner_advance:
    INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 inner ;;
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
inner:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR9 LR9 {{ cr.tiles }} ; DEC LR12 1 ;;
    BNE LR12 CR0 inner_advance ;;
    B store_tile ;;
fast64:
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; DEC LR12 2 ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
fast64_loop:
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; DEC LR12 1 ; BNE LR12 CR1 fast64_loop ;;
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.dsfull }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR15 1 ; ADD LR9 LR9 {{ cr.tiles }} ;;
store_tile:
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    ADD LR7 LR7 {{ cr.arows }} ; INC LR8 1 ; INC LR4 1 ;;
    BLT.S LR8 {{ cr.n }} row ;;
    INC LR5 1 ;;
    BEQ LR5 {{ cr.b }} done ;;
    SUB LR3 LR9 LR10 ; INC LR6 1 ; ADD LR2 LR2 {{ cr.k }} ;;
    INC LR3 1 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
normalize:
    BLT.S LR2 LR11 normalized ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B normalize ;;
normalized:
    BLT.S LR6 CR0 head ;;
    ADD LR1 LR1 LR14 ; ADD LR3 LR3 LR13 ; SET LR6 CR0 ;;
    SET LR2 CR0 ; B head ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsfull }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B tile ;;
done:
    HALT ;;
