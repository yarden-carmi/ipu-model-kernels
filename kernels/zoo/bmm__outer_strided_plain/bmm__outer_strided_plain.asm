{# A feature row spans query positions. Broadcast each key feature directly
   from the packed RHS row; the scalar multiply by one is an identity. #}
{% macro product(first=false) -%}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro load_a() -%}
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR15 CR0 ; SET LR3 {{ cr.grid }}.L ;;
    DEC LR15 1 ;;
batch:
    SET LR4 {{ cr.s0_n }} ;;
column:
    SET LR5 {{ cr.out0_d1 }} ; SET LR6 LR1 ; SET LR7 LR2 ;;
    SET LR8 CR0 ;;
head:
    SET LR9 CR0 {% if s0_k == 64 %}; LD.MULT R0 LR7 {{ cr.in1 }} {% endif %};;
tile:
    ADD LR10 LR6 LR9 ; SET LR11 LR8 ; SET LR12 LR7 ;;
{% if s0_k != 64 %}
    LD.MULT R0 LR12 {{ cr.in1 }} ; SET LR13 {{ cr.reduce }}.L ;;
{% endif %}
    {{ load_a() }} ;;
    {{ product(true) }} ; {{ load_a() }} ; ADD LR10 LR10 {{ cr.atiles }} ;;
    SET LR14 CR0 ;;
    INC LR14 62 {% if s0_k != 64 %}; B mac {% endif %};;
{% if s0_k != 64 %}
next_block:
    {{ load_a() }} ; ADD LR10 LR10 {{ cr.atiles }} ; SET LR14 CR0 ;;
    INC LR14 63 ;;
{% endif %}
mac:
    {{ product() }} ; {{ load_a() }} ; ADD LR10 LR10 {{ cr.atiles }} ; INC.MODP2 LR11 CR1 7 ; DEC LR14 1 ; BNE LR14 CR1 mac ;;
{% if s0_k != 64 %}
    {{ product() }} ; INC.MODP2 LR11 CR1 7 ; DEC LR13 1 ; BEQ LR13 CR1 tile_done ;;
    BNE LR11 {{ cr.reduce }}.H next_block ;;
    INC LR12 1 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ; B next_block ;;
tile_done:
{% else %}
    {{ product() }} ; INC.MODP2 LR11 CR1 7 ;;
{% endif %}
    INC LR9 1 ;;
    BEQ LR9 {{ cr.grid }}.H tail ;;
    {{ store('L') }} ; INC LR15 1 ; B tile ;;
tail:
    {{ store('H') }} ; INC LR15 1 ; ADD LR6 LR6 {{ cr.ahead }} ; DEC LR5 1 ; BEQ LR5 CR1 column_done ;;
    INC.MODP2 LR11 CR1 7 ; SET LR7 LR12 ;;
    SET LR8 LR11 ; BNE LR11 CR0 head ;;
    INC LR7 1 ; B head ;;
column_done:
    ADD LR2 LR2 {{ cr.bstride }} ; DEC LR4 1 ; BNE LR4 CR1 column ;;
    SET LR1 LR6 ; DEC LR3 1 ; BNE LR3 CR1 batch ;;
    HALT ;;
