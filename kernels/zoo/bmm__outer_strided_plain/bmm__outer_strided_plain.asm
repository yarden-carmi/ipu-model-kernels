{% macro mac(first=false) -%}
    MULT.RC.VE LR1 LR12 0 LR1 {{ cr.dsout }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro next_product(first=false, branch='') -%}
    {{ mac(first) }} ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR1 ; ADD LR10 LR10 {{ cr.tiles }}.L ; INC LR12 1 {{ branch }} ;;
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.dsout }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5
{%- endmacro %}
{% macro segment(tag, first=false) %}
{{ tag }}:
    SET LR15 LR12 ; DEC LR12 1 ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR1 ; ADD LR10 LR10 {{ cr.tiles }}.L ; INC LR15 61 ;;
    {{ next_product(first) }}
{{ tag }}_mac:
    {{ next_product(false, '; BLT.S LR12 LR15 ' ~ tag ~ '_mac') }}
    {{ mac() }} ; INC LR12 1 ; DEC LR13 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR4 {{ cr.s0_n }} ;;
token:
    SET LR6 LR2 ; SET LR7 LR3 ; SET LR14 CR0 ;;
    SET LR8 {{ cr.counts }}.H ; BEQ {{ cr.counts }}.L CR1 fast_token ;;
head:
    SET LR9 {{ cr.tiles }}.H ;;
tile:
    SUB LR10 LR6 {{ cr.tiles }}.L ; SET LR11 LR7 ; SET LR12 LR14 ;;
    SET LR13 {{ cr.counts }}.L ;;
    {{ segment('first', true) }}
    B segment_done ;;
    {{ segment('more') }}
segment_done:
    INC.MODP2 LR12 CR1 7 ;;
    BNE LR12 CR0 segment_next ;;
    INC LR11 1 ;;
segment_next:
    BNE LR13 CR0 more ;;
    BEQ LR9 CR1 tail ;;
    {{ store('L') }} ; INC LR5 1 ; INC LR6 1 ; DEC LR9 1 ; B tile ;;
tail:
    {{ store('H') }} ; INC LR5 1 ; INC LR6 1 ; DEC LR8 1 ;;
    ADD LR6 LR6 LR0 ; SET LR7 LR11 ; SET LR14 LR12 ; BNE LR8 CR0 head ;;
next_token:
    ADD LR3 LR3 {{ cr.btiles }} ; DEC LR4 1 ; BNE LR4 CR1 token ;;
    ADD LR2 LR2 {{ cr.astep }} ; ADD LR3 LR3 {{ cr.bgap }} ; BLT.S LR5 {{ cr.endrow }} batch ;;
    HALT ;;

# A 64-feature head fits in one RHS row. Keep that row resident for all M tiles.
fast_token:
    DEC LR14 1 ;;
fast_head:
    LD.MULT R0 LR7 {{ cr.in1 }} ; SET LR9 {{ cr.tiles }}.H ; SET LR15 LR14 ;;
    INC LR15 62 ;;
fast_tile:
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR1 ; SET LR10 LR6 ; SET LR12 LR14 ;;
    {{ next_product(true) }}
fast_mac:
    {{ next_product(false, '; BLT.S LR12 LR15 fast_mac') }}
    BEQ LR9 CR1 fast_tail ;;
    {{ mac() }} ; {{ store('L') }} ; INC LR12 1 ; INC LR5 1 ; INC LR6 1 ;;
    DEC LR9 1 ; B fast_tile ;;
fast_tail:
    {{ mac() }} ; {{ store('H') }} ; INC LR12 1 ; INC LR5 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 next_token ;;
    ADD LR6 LR6 LR0 ;;
    INC LR6 1 ; BLT.S LR14 CR0 fast_upper ;;
    SET LR14 CR0 ; INC LR7 1 ; B fast_token ;;
fast_upper:
    INC LR14 64 ; B fast_head ;;
