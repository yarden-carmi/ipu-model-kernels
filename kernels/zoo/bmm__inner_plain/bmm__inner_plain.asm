{# Stream RHS columns and reduce each dot into an output lane. #}
{% macro columns(tag, width, first) %}
{{ tag }}:
    SET LR7 CR0 ; SET LR9 LR12 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    DEC LR7 1 ; LD.MULT R0 LR9 {{ cr.rhs_start }} ;;
{% if n > 1 %}
{{ tag }}_loop:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ width }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ width }} ; INC LR7 1 ; ADD LR9 LR9 {{ cr.strides }}.H ; LD.MULT R0 LR9 {{ cr.rhs_start }} ; BLT.S LR7 LR15 {{ tag }}_loop ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ width }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ width }} ; INC LR7 1 ;;
    INC LR5 1 ; INC LR12 1 ; DEC LR11 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
    SET LR15 {{ cr.n }} ;;
    DEC LR15 3 ;;
group:
    SET LR2 LR1 ; SET LR3 LR14 ;;
head:
    SET LR4 {{ cr.m }} ;;
row:
    SET LR12 LR2 ; SET LR11 LR13 ;;
{% if k <= 128 %}
    {{ columns('first_tail', 'H', true) }}
{% else %}
    {{ columns('first_full', 'L', true) }}
more:
    BEQ LR11 CR1 tail ;;
    {{ columns('more_full', 'L', false) }}
    B more ;;
    {{ columns('tail', 'H', false) }}
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ; DEC LR4 1 ;;
    INC LR6 1 ; BNE LR4 CR0 row ;;
    ADD LR2 LR2 {{ cr.head_stride }} ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    ADD LR1 LR1 {{ cr.group_stride }} ;;
    BNE LR1 {{ cr.rhs_end }} group ;;
    HALT ;;
