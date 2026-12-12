{# Keep the seed's head/row/K-chunk traversal. The RHS now supplies a
   full tile of columns per feature; the query scalar comes from R0. #}
{% macro mac(first) -%}
MULT.RC.VE LR0 LR13 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro load_next() -%}
LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; ADD LR9 LR9 {{ cr.tiles }}
{%- endmacro %}
{% macro store(half) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; DEC LR4 1 ; INC LR5 1 ;;
head:
    SET LR7 LR1 ; SET LR8 CR0 ;;
    INC LR8 1 ;;
row:
    SET LR10 CR0 ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR13 LR2 ;;
    ADD LR12 LR2 {{ cr.k }} ; LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR14 CR0 ;;
    INC LR14 127 ; DEC LR12 1 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    BGE.S LR12 LR14 first_limit ;;
    SET LR14 LR12 ;;
first_limit:
    BEQ LR13 LR14 first_last ; DEC LR13 1 ; DEC LR14 2 ;;
    {{ mac(true) }} ; {{ load_next() }} ; INC LR13 1 ;;
    BLE.S LR13 LR14 reduce ;;
    B last ;;
first_last:
    {{ mac(true) }} ; INC LR13 1 ; B chunk_end ;;
reduce:
    {{ mac(false) }} ; {{ load_next() }} ; INC LR13 1 ; BLT.S LR13 LR14 reduce ;;
last:
    {{ mac(false) }} ; INC LR13 1 ;;
chunk_end:
    BLE.S LR12 LR13 tile_end ;;
    DEC LR12 128 ; INC LR11 1 ; SET LR13 CR0 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR14 LR13 ; DEC LR13 1 ;;
    INC LR14 127 ;;
    {{ load_next() }} ; BGE.S LR12 LR14 next_limit ;;
    SET LR14 LR12 ;;
next_limit:
    DEC LR14 2 ;;
    BLE.S LR13 LR14 reduce ;;
    B last ;;
tile_end:
    INC LR10 1 ;;
    BEQ LR10 {{ cr.tiles }} row_end ;;
    {{ store('L') }} ; INC LR4 1 ; B tile ;;
row_end:
    {{ store('H') }} ; INC LR4 1 ; INC LR8 1 ; ADD LR7 LR7 {{ cr.arows }} ; BLT.S LR8 {{ cr.m }} row ;;
    INC LR5 1 ; BEQ LR5 {{ cr.b }} done ;;
    ADD LR3 LR9 LR15 ; ADD LR2 LR2 {{ cr.k }} ; INC LR6 1 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
normalize_head:
    BLT.S LR2 LR14 head_ready ;;
    DEC LR2 128 ; INC LR1 1 ; B normalize_head ;;
head_ready:
    BLT.S LR6 {{ cr.out0_d1 }} head ;;
    ADD LR1 LR1 {{ cr.agap }} ; SET LR2 CR0 ; SET LR6 CR0 ; B head ;;
done:
    HALT ;;
