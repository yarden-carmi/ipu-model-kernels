{# One accumulator covers a tile of M. A is kept one load ahead;
   a B row supplies two successive K scalars when N is 64. #}
{% macro mac(scalar, first=false) -%}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
{% macro load_a() -%}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; ADD LR8 LR8 {{ cr.tiles }}
{%- endmacro %}
{% macro load_b() -%}
    LD.MULT R0 LR9 {{ cr.in1 }} ; INC LR9 1
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1
{%- endmacro %}

    SET LR0 CR0 ;;
    SUB LR1 LR0 {{ cr.tiles }} ; SUB LR2 LR0 CR1 ;;
    SUB LR3 LR0 CR1 ; SET LR4 {{ cr.heads }} ;;
head:
    SET LR5 CR0 ;;
column:
    SET LR7 LR1 ; SET LR6 {{ cr.tiles }} ; ADD LR13 LR5 {{ cr.narrow }} ;;
tile:
    SET LR8 LR7 ; SET LR9 LR2 ; SET LR11 {{ cr.brows }} ;;
    {{ load_b() }} ;;
    {{ load_a() }} ; BEQ {{ cr.narrow }} CR0 wide_first ;;
    {{ mac('LR5', true) }} ; {{ load_a() }} ; BEQ LR11 CR1 pair_last ;;
pair_second:
    {{ mac('LR13') }} ; {{ load_b() }} ; DEC LR11 1 ;;
    {{ load_a() }} ;;
    {{ mac('LR5') }} ; {{ load_a() }} ; BLT.S CR1 LR11 pair_second ;;
pair_last:
    {{ mac('LR13') }} ; B save ;;

wide_first:
    {{ mac('LR5', true) }} ; {{ load_b() }} ; DEC LR11 1 ;;
wide_next:
    {{ load_a() }} ;;
    {{ mac('LR5') }} ; BEQ LR11 CR1 save ;;
    {{ load_b() }} ; DEC LR11 1 ; B wide_next ;;

save:
    BEQ LR6 CR1 tail ;;
    {{ store('L') }} ; INC LR7 1 ; DEC LR6 1 ; B tile ;;
tail:
    {{ store('H') }} ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.n }} column ;;
    ADD LR1 LR1 {{ cr.astep }} ; SET LR2 LR9 ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    HALT ;;
