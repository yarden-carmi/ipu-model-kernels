{% macro dot(slot, half, first) %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }}
{%- endmacro %}
{% macro columns(tag, half, first) %}
{{ tag }}:
    SET LR7 CR0 ; SET LR9 LR12 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    ADD LR5 LR5 {{ cr.strides }}.L ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR10 ;;
    ADD LR5 LR5 {{ cr.strides }}.L ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR8 ;;
    ADD LR5 LR5 {{ cr.strides }}.L ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR13 ;;
    SUB LR5 LR5 {{ cr.strides }}.L ;;
    SUB LR5 LR5 {{ cr.strides }}.L ;;
    SUB LR5 LR5 {{ cr.strides }}.L ; DEC LR7 1 ; LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
{{ tag }}_loop:
    {{ dot('LR0', half, first) }} ; INC LR7 1 ;;
    {{ dot('LR10', half, first) }} ; ADD LR7 LR7 {{ cr.nsteps }}.L ;;
    {{ dot('LR8', half, first) }} ; ADD LR7 LR7 {{ cr.nsteps }}.L ;;
    {{ dot('LR13', half, first) }} ; ADD LR7 LR7 {{ cr.nsteps }}.L ;;
    SUB LR7 LR7 {{ cr.nsteps }}.H ; ADD LR9 LR9 {{ cr.strides }}.H ; LD.MULT R0 LR9 {{ cr.rhs_start }} ; BLT.S LR7 LR15 {{ tag }}_loop ;;
    INC LR5 1 ; INC LR12 1 ;
    {% if half == 'L' %} DEC LR11 1 ; B more_dispatch {% else %} B store {% endif %} ;;
{% endmacro %}
    INC LR10 128 ;;
    INC LR8 128 ; INC LR13 128 ;;
    INC LR8 128 ; INC LR13 128 ;;
    INC LR13 128 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.rows_heads }}.H ;;
head:
    SET LR4 {{ cr.rows_heads }}.L ;;
pair:
    SET LR12 LR2 ; SET LR11 LR14 ;;
    BEQ LR11 CR1 first_tail ;;
    {{ columns('first_full', 'L', true) }}
    {{ columns('first_tail', 'H', true) }}
more_dispatch:
    BEQ LR11 CR1 more_tail ;;
    {{ columns('more_full', 'L', false) }}
    {{ columns('more_tail', 'H', false) }}
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; DEC LR4 4 ;;
    ADD LR5 LR5 {{ cr.strides }}.L ;;
    ADD LR5 LR5 {{ cr.strides }}.L ;;
    ADD LR5 LR5 {{ cr.strides }}.L ; BNE LR4 CR0 pair ; INC LR6 1 ;;
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ;;
    BNE LR1 {{ cr.rhs_end }} group ;;
    HALT ;;
