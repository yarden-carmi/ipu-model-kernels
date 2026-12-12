{# Each B row contains 128 keys at a single feature. Multiply it by
   the query feature selected from the original feature-major A row. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR15 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro next_b() -%}
    ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR15 1 ;
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;
{%- endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR6 {{ cr.out0_d0 }} ;;
    DEC LR4 1 ;;
batch:
    SET LR5 {{ cr.out0_d1 }} ;;
head:
    SET LR7 LR1 ; SET LR8 {{ cr.s0_m }} ;;
row:
    SET LR10 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
tile:
    ADD LR9 LR3 LR10 ; SET LR11 LR7 ; SET LR13 {{ cr.s0_k }} ;;
    SET LR15 LR2 ; SET LR12 LR2 ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    INC LR12 61 ; DEC LR15 1 ;;
    {{ mac(true) }} {{ next_b() }} ;;
reduce:
    {{ mac() }} {{ next_b() }} BLT.S LR15 LR12 reduce ;;
    {% if s0_k > 64 %}
    DEC LR13 64 ;;
    BEQ LR13 CR0 last_feature ;;
    {{ mac() }} ADD LR9 LR9 {{ cr.tiles }} ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR15 1 ;;
    INC.MODP2 LR15 CR1 7 ;;
    BNE LR15 CR0 load_chunk ;;
    INC LR11 1 ;;
load_chunk:
    LD.MULT R0 LR11 {{ cr.in0 }} ; SET LR12 LR15 ;;
    INC LR12 61 ; DEC LR15 1 ; B reduce ;;
    {% endif %}
last_feature:
    INC LR15 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.tiles }} full_tile ;;
    {{ mac() }} {{ store('H') }} ADD LR7 LR7 {{ cr.arows }} ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    INC LR9 1 ; ADD LR2 LR2 {{ cr.s0_k }} ;;
    SET LR3 LR9 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
normalize:
    BLT.S LR2 LR11 head_end ;;
    SUB LR2 LR2 LR11 ; INC LR1 1 ; B normalize ;;
head_end:
    DEC LR5 1 ; BNE LR5 CR1 head ;;
    DEC LR6 1 ; BEQ LR6 CR1 done ;;
    ADD LR1 LR1 {{ cr.agap }} ; ADD LR3 LR3 LR14 ; SET LR2 CR0 ; B batch ;;
full_tile:
    {% if s0_k > 64 %}
    {{ mac() }} {{ store('L') }} LD.MULT R0 LR7 {{ cr.in0 }} ; B tile ;;
    {% else %}
    {{ mac() }} {{ store('L') }} B tile ;;
    {% endif %}
done:
    HALT ;;
