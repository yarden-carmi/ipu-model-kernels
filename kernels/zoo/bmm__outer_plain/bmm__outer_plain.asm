{# Keep the group/head/column traversal and first/continuation reductions.
   With m on the lanes, each RHS scalar updates a whole output row. #}
{% macro product(first) %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.out_width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; ADD LR8 LR8 {{ cr.chunks }} ; INC LR10 1 ; DEC LR12 1 ; BLT.S LR10 LR11 reduce ;;
{% endmacro %}
{% macro store(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR6 1 ;;
{% endmacro %}
    SET LR13 CR0 ;;
    INC LR13 126 ; DEC LR6 1 ;;
group:
    # Prime R0 in case the view starts in the second slot of a one-row pair.
    SET LR4 LR1 ; SET LR3 {{ cr.slot_info }}.H ; LD.MULT R0 LR2 {{ cr.rhs_start }} ;;
head:
    SET LR14 {{ cr.n }} ;;
column:
    SET LR7 CR0 ;;
chunk:
    ADD LR8 LR5 LR7 ; SET LR9 LR2 ; SET LR12 {{ cr.k }} ; BEQ LR3 CR0 even ;;
    ADD LR9 LR9 {{ cr.second_row }} ; SET LR10 {{ cr.slot_info }}.L ; BEQ {{ cr.pair_rows }} CR1 cached ;;
    B first ;;
cached:
    ADD LR11 LR10 LR12 ; B first_ready ;;
even:
    SET LR10 CR0 ;;
first:
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; ADD LR11 LR10 LR12 ;;
first_ready:
    DEC LR11 2 ; DEC LR10 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    BLT.S LR11 LR13 first_product ;;
    SET LR11 LR13 ;;
first_product:
    {{ product(true) }}
    B boundary ;;
reduce:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    {{ product(false) }}
boundary:
    BEQ LR12 CR0 finish ;;
    INC LR9 1 ; SET LR10 CR0 ; SET LR11 LR12 ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; DEC LR10 1 ; DEC LR11 2 ;;
    BLT.S LR11 LR13 reduce ;;
    SET LR11 LR13 ; B reduce ;;
finish:
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.chunks }} full ;;
    {{ store('H') }}
    BEQ LR3 CR0 even_done ;;
    ADD LR2 LR2 {{ cr.pair_rows }} ; SET LR3 CR0 ; B column_done ;;
even_done:
    SET LR3 CR1 ;;
column_done:
    DEC LR14 1 ; BNE LR14 CR1 column ;;
    SUB LR5 LR8 LR7 ; DEC LR4 1 ;;
    INC LR5 1 ; BNE LR4 CR0 head ;;
    ADD LR2 LR2 {{ cr.group_skip }} ; DEC LR15 1 ; BNE LR15 CR1 group ;;
    HALT ;;
full:
    {{ store('L') }}
    B chunk ;;
