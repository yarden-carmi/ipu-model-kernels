{# Stream A's rows over K, broadcasting the selected packed RHS column. #}
{% macro mac(first=false) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{% endmacro %}
{% macro next_a() %}
    ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;
{% endmacro %}
{% macro next_b() %}
    ADD LR7 LR7 {{ cr.bstride }} ; LD.MULT R0 LR7 {{ cr.in1 }} ;
{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; DEC LR4 1 ;;
head:
    SET LR1 LR2 ; SET LR11 LR13 ; SET LR5 CR0 ;;
column:
    SET LR6 CR0 ;;
tile:
    ADD LR9 LR8 LR6 ; SET LR7 LR1 ; SET LR10 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR7 {{ cr.in1 }} ; DEC LR10 2 ;;
    BLT.S LR10 CR0 single ;;
    {{ mac(true) }} {{ next_b() }} ;;
    {{ next_a() }} BEQ LR10 CR0 last ;;
reduce:
    {{ mac() }} {{ next_b() }} DEC LR10 1 ;;
    {{ next_a() }} BLT.S CR0 LR10 reduce ;;
last:
    {{ mac() }} INC LR6 1 ; B tile_done ;;
single:
    {{ mac(true) }} INC LR6 1 ;;
tile_done:
    BEQ LR6 {{ cr.tiles }} tail_store ;;
    {{ store('L') }} B tile ;;
tail_store:
    {{ store('H') }} INC LR5 1 ; INC LR11 1 ;;
    BEQ LR5 {{ cr.n }} next_head ;;
    BLT.S LR11 LR15 column ;;
    SET LR11 CR0 ; INC LR1 1 ; B column ;;
next_head:
    INC LR3 1 ; INC LR12 1 ; ADD LR2 LR2 {{ cr.head_config }}.L ;;
    ADD LR13 LR13 {{ cr.head_config }}.H ; INC LR9 1 ; BEQ LR3 {{ cr.b }} done ;;
    SET LR8 LR9 ; BLT.S LR13 LR15 head_plane ;;
    DEC LR13 128 ; INC LR2 1 ;;
head_plane:
    SET LR1 LR12 ;;
    INC.MODP2 LR1 CR0 2 ;;
    BNE LR1 CR0 plane_check ;;
    BEQ LR13 CR0 plane_check ;;
    SET LR13 CR0 ; INC LR2 1 ;;
plane_check:
    BLT.S LR12 {{ cr.heads }} head ;;
    SET LR12 CR0 ; SET LR13 CR0 ; ADD LR2 LR2 LR14 ;;
    B head ;;
done:
    HALT ;;
