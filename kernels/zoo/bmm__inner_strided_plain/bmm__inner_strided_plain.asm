{# The heads view is head-major in logical flat storage. A cursor walks
   K-element tokens, skipping physical padding at each stored-row boundary. #}
{% macro advance(row, lane, rem, origin, half, tag) %}
    BEQ {{ rem }} CR0 {{ tag }}_wrap ;;
    BLT.S {{ lane }} {{ 'LR14' if half == 'H' else 'LR1' }} {{ tag }}_ready ;;
    DEC {{ lane }} 128 ; INC {{ row }} 1 ; B {{ tag }}_ready ;;
{{ tag }}_wrap:
    SET {{ lane }} {{ origin }} ; SET {{ rem }} {{ cr.tokens }}.{{ half }} ; INC {{ row }} 1 ;;
{{ tag }}_ready:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; SET LR3 CR0 ; SET LR4 {{ cr.tokens }}.H ;;
    SET LR5 CR0 ; SET LR12 {{ cr.nt }}.L ;;
    DEC LR5 1 ;;
b_tile:
    SET LR6 CR0 ; SET LR11 LR12 ; BLT.S LR12 LR1 b_feature ;;
    SET LR11 LR1 ;;
b_feature:
    SET LR7 LR2 ; ADD LR8 LR3 LR6 ; SET LR9 LR4 ;;
    SET LR10 CR0 ; ADD LR14 LR1 LR6 ; SET LR15 LR11 ;;
    DEC LR10 1 ;;
b_load:
    LD.MULT R0 LR7 {{ cr.in1 }} ;;
b_gather:
    MULT.EE LR8 CR1 0 LR0 {{ cr.one }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR10 {{ cr.one }}.L ;
    INC LR10 1 ; DEC LR9 1 ;;
    ADD LR8 LR8 {{ cr.km }}.L ; BEQ LR9 CR0 b_wrap ;;
    BLT.S LR8 LR14 b_same_row ;;
    DEC LR8 128 ; INC LR7 1 ; B b_next_row ;;
b_wrap:
    SET LR8 LR6 ; SET LR9 {{ cr.tokens }}.H ; INC LR7 1 ;;
b_next_row:
    DEC LR15 1 ; BNE LR15 CR1 b_load ;;
    B b_store ;;
b_same_row:
    DEC LR15 1 ; BNE LR15 CR1 b_gather ;;
b_store:
    BEQ LR11 LR1 b_store_full ;;
    INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.H {{ cr.qf_in1 }}.L {{ cr.packed }} LR5 ; B b_feature_done ;;
b_store_full:
    INC LR5 1 ; ACTIVATE.QUANTIZE identity {{ cr.outds }}.L {{ cr.qf_in1 }}.L {{ cr.packed }} LR5 ;;
b_feature_done:
    BEQ LR6 {{ cr.km1 }} b_tile_done ;;
    INC LR6 1 ; B b_feature ;;
b_tile_done:
    SET LR2 LR7 ; SUB LR3 LR8 LR6 ; SET LR4 LR9 ;;
    SUB LR12 LR12 LR11 ; ADD LR15 LR5 CR1 ;;
    BEQ LR15 {{ cr.packed_rows }} a_start ;;
    BNE LR12 CR0 b_tile ;;
    SET LR12 {{ cr.nt }}.L ; B b_tile ;;

{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.outds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
a_start:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 {{ cr.tokens }}.L ;;
    SET LR5 CR0 ; SET LR6 CR0 ;;
a_head:
    SET LR15 {{ cr.nt }}.H ;;
a_tile:
    SET LR7 LR2 ; SET LR8 LR3 ; SET LR9 LR4 ;;
    SET LR13 LR6 ; SET LR14 {{ cr.km }}.H ;;
a_row:
    LD.MULT R0 LR7 {{ cr.in0 }} ; SET LR10 LR5 ; SET LR11 LR8 ; ADD LR12 LR8 {{ cr.km1 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; BEQ LR11 LR12 a_single ;;
    DEC LR12 1 ;;
    {{ mac(true) }} LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ; BEQ LR11 LR12 a_last ;;
    DEC LR12 1 ;;
a_reduce:
    {{ mac() }} LD.MULT.CYCLIC LR10 {{ cr.packed }} LR0 ; INC LR10 1 ; INC LR11 1 ; BLT.S LR11 LR12 a_reduce ;;
a_last:
    {{ mac() }} INC LR11 1 ; BEQ LR15 CR1 a_store_tail ;;
    B a_store_full ;;
a_single:
    {{ mac(true) }} BEQ LR15 CR1 a_store_tail ;;
a_store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;
    B a_advance ;;
a_store_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
a_advance:
    ADD LR13 LR13 {{ cr.nt }}.H ;;
    ADD LR8 LR8 {{ cr.km }}.L ; DEC LR9 1 ; DEC LR14 1 ;;
    {{ advance('LR7', 'LR8', 'LR9', 'CR0', 'L', 'a_cursor') }}
    BNE LR14 CR0 a_row ;;
    ADD LR5 LR5 {{ cr.km }}.L ; DEC LR15 1 ; INC LR6 1 ;;
    BEQ LR5 {{ cr.packed_rows }} done ;;
    BNE LR15 CR0 a_tile ;;
    SET LR2 LR7 ; SET LR3 LR8 ; SET LR4 LR9 ;;
    SUB LR6 LR13 {{ cr.nt }}.H ;;
    INC LR6 1 ; B a_head ;;
done:
    HALT ;;
