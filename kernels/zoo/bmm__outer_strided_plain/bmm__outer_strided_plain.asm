{# Broadcast the head lane of A against one contiguous tile of B. #}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ;;
group:
    SET LR3 CR0 ; SET LR6 LR2 ; SET LR5 LR1 ;;
    SET LR11 CR0 ;;
head:
    SET LR4 LR5 ; SET LR14 {{ cr.limits }}.L ; SET LR12 LR3 ;;
    SET LR11 CR0 ; B normalize_a ;;
row:
    SET LR8 CR0 ;;
tile:
    SET LR9 LR4 ; ADD LR10 LR6 LR8 ; SET LR13 {{ cr.k }} ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ; ADD LR9 LR9 {{ cr.strides }}.L ; DEC LR13 1 ;;
    BEQ LR13 CR0 single ;;
    {{ mac(true) }} LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.strides }}.H ;;
    B fetch_b ;;
inner:
    {{ mac() }} LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR10 LR10 {{ cr.strides }}.H ;;
fetch_b:
    LD.MULT.CYCLIC LR10 {{ cr.bstart }} LR0 ; ADD LR9 LR9 {{ cr.strides }}.L ; DEC LR13 1 ; BNE LR13 CR1 inner ;;
    {{ mac() }} B store_tile ;;
single:
    {{ mac(true) }} ;;
store_tile:
    INC LR8 1 ;;
    BEQ LR8 {{ cr.strides }}.H tail ;;
    {{ store('L') }} ;;
    INC LR7 1 ; B tile ;;
tail:
    {{ store('H') }} ; DEC LR14 1 ;;
    INC LR7 1 ; BEQ LR14 CR0 next_head ;;
    ADD LR4 LR4 {{ cr.arow_step }} ; ADD LR12 LR12 {{ cr.limits }}.H ;;
    {# The view's flattened (token, head) index crosses into the next
       stored head whenever it wraps the stored token dimension. #}
normalize_a:
    BLT.S LR12 {{ cr.limits }}.L row ;;
    SUB LR12 LR12 {{ cr.limits }}.L ; INC.MODP2 LR11 CR1 7 ; SUB LR4 LR4 {{ cr.agroup }} ;;
    BNE LR11 CR0 normalize_a ;;
    INC LR4 1 ; B normalize_a ;;
next_head:
    INC LR3 1 ; ADD LR6 LR6 {{ cr.bstep }} ; ADD LR5 LR5 {{ cr.arow }} ;;
    BEQ LR3 {{ cr.limits }}.H next_group ;;
    B head ;;
next_group:
    ADD LR1 LR1 {{ cr.agroup }} ; ADD LR2 LR2 {{ cr.bgroup }} ; BNE LR7 LR15 group ;;
    HALT ;;
