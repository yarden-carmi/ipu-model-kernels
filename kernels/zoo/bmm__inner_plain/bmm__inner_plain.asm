{# Keep the two queries in cyclic slots, streaming one RHS row for both
   products. Each K chunk accumulates into the same packed output lanes. #}
{% macro dot(slot, lane, half, first) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} {{ lane }} {{ cr.widths }}.{{ half }}
{%- endmacro %}

{% macro columns(tag, half, first) %}
{{ tag }}:
    SET LR7 CR0 ; SET LR8 {{ cr.n }} ; SET LR9 LR12 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    DEC LR7 1 ; DEC LR8 1 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR10 ;;
    LD.MULT R0 LR9 {{ cr.rhs_start }} ; BEQ LR7 LR15 {{ tag }}_last ;;
{{ tag }}_loop:
    {{ dot('LR0', 'LR7', half, first) }} ; INC LR7 1 ;;
    {{ dot('LR10', 'LR8', half, first) }} ; INC LR8 1 ; LD.MULT R0 LR9 {{ cr.rhs_start }} ; ADD LR9 LR9 {{ cr.strides }}.H ; BLT.S LR7 LR15 {{ tag }}_loop ;;
{{ tag }}_last:
    {% if half == 'L' %}
    {{ dot('LR0', 'LR7', half, first) }} ; INC LR7 1 ; INC LR5 1 ; INC LR12 1 ;;
    {{ dot('LR10', 'LR8', half, first) }} ; INC LR8 1 ; INC LR13 1 ;
    DEC LR11 1 ; B more_dispatch ;;
    {% else %}
    {{ dot('LR0', 'LR7', half, first) }} ; INC LR7 1 ; INC LR5 1 ; INC LR8 1 ;;
    {{ dot('LR10', 'LR8', half, first) }} ; INC LR13 1 ; INC LR12 1 ; DEC LR4 2 ;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; B store ;;
    {% endif %}
{% endmacro %}

    INC LR10 128 ;;
    SET LR11 CR0 ;;
    INC LR11 62 ;;
    BNE LR15 LR11 group ;;
    SET LR11 CR1 ;;
    INC LR11 1 ;;
    BNE LR14 LR11 group ;;
    BNE {{ cr.widths }}.L {{ cr.widths }}.H group ;;
    ADD LR7 LR10 LR10 ;;
    ADD LR8 LR7 LR10 ;;
    B fast_group ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.rows_heads }}.H ;;
head:
    SET LR4 {{ cr.rows_heads }}.L ;;
pair:
    SET LR12 LR2 ; ADD LR13 LR5 {{ cr.strides }}.L ; SET LR11 LR14 ;;
    BEQ LR11 CR1 first_tail ;;
    {{ columns('first_full', 'L', true) }}
    {{ columns('first_tail', 'H', true) }}
more_dispatch:
    BEQ LR11 CR1 more_tail ;;
    {{ columns('more_full', 'L', false) }}
    {{ columns('more_tail', 'H', false) }}
store:
    SET LR5 LR13 ; BNE LR4 CR0 pair ; INC LR6 1 ;;
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ;;
    BNE LR1 {{ cr.rhs_end }} group ;;
    HALT ;;

{# For two full K chunks, keep both chunks of each of two query rows
   resident while streaming the 64 RHS columns. #}
fast_group:
    SET LR2 LR1 ; SET LR3 {{ cr.rows_heads }}.H ;;
fast_head:
    SET LR4 {{ cr.rows_heads }}.L ;;
fast_pair:
    ADD LR13 LR5 {{ cr.strides }}.L ; SET LR9 LR5 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR10 ;;
    INC LR13 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR7 ;;
    LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR8 ;;
    SET LR9 LR2 ; SET LR11 CR0 ; SET LR12 {{ cr.n }} ; LD.MULT R0 LR2 {{ cr.rhs_start }} ;;
    DEC LR11 1 ; DEC LR12 1 ; BEQ LR4 LR14 fast_last_col ;;
    B fast_col ;;
fast_ready:
    SET LR9 LR2 ; ADD LR12 LR15 CR1 ; INC LR6 1 ; LD.MULT R0 LR2 {{ cr.rhs_start }} ; BEQ LR4 LR14 fast_last_col ;;
{% macro fast_columns(tag) %}
{{ tag }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.widths }}.L ; INC LR11 1 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.widths }}.L ; INC LR12 1 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.widths }}.L ; ADD LR9 LR9 {{ cr.strides }}.H ; LD.MULT R1 LR9 {{ cr.rhs_start }} ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.widths }}.L ; LD.MULT R0 LR9 {{ cr.rhs_start }} ; DEC LR9 1 ; BLT.S LR11 LR15 {{ tag }} ;;
{% endmacro %}
    {{ fast_columns('fast_col') }}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.widths }}.L ; INC LR11 1 ; ADD LR5 LR13 CR1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.widths }}.L ; INC LR12 1 ; ADD LR13 LR5 {{ cr.strides }}.L ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR10 ;;
    MULT.RC.VV LR7 R1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.widths }}.L ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR7 ;;
    MULT.RC.VV LR8 R1 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.widths }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR13 1 ; DEC LR4 2 ; SUB LR11 LR0 CR1 ; LD.MULT.CYCLIC LR13 {{ cr.in0 }} LR8 ; B fast_ready ;;
    {{ fast_columns('fast_last_col') }}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.widths }}.L ; INC LR11 1 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR12 {{ cr.widths }}.L ; INC LR12 1 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
    MULT.RC.VV LR7 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.widths }}.L ;;
    MULT.RC.VV LR8 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR12 {{ cr.widths }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; INC LR13 1 ; DEC LR4 2 ;;
    SET LR5 LR13 ; INC LR6 1 ; BNE LR4 CR0 fast_pair ;;
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 fast_head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ;;
    BNE LR1 {{ cr.rhs_end }} fast_group ;;
    HALT ;;
