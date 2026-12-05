{% macro lane() %}
    SET LR3 {{ cr.groups }}.L ;;
    SUB LR3 LR3 LR12 ;;
    ADD LR3 LR3 LR3 ;;
    ADD LR3 LR3 LR3 ;;
    ADD LR3 LR3 LR15 ;;
{% endmacro %}
{% macro even(first) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR7 LR7 {{ cr.steps }}.L ; ADD LR6 LR6 {{ cr.rsteps }}.L ;;
{% endmacro %}
{# Each row of the left view visits the interleaved stored heads in
   steps of four. The right operand is packed in pairs along its lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ;;
    SET LR15 CR0 ;;
group:
    SET LR12 {{ cr.groups }}.L ;;
head:
    SET LR14 CR0 ; SET LR2 CR0 ; SET LR5 {{ cr.sizes }}.L ;;
    SET LR13 {{ cr.wrap }} ;;
    {{ lane() }}
row:
    SET LR10 CR0 ;;
tile:
    SET LR7 LR2 ; ADD LR6 LR4 LR10 ; SET LR8 {{ cr.sizes }}.H ;;
    LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.rhs_start }} LR0 ;;
    {{ even(true) }}
    LD.MULT.CYCLIC LR6 {{ cr.rhs_start }} LR0 ; BEQ LR8 CR1 last ;;
odd:
    MULT.RC.VE LR9 LR3 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR7 {{ cr.in0 }} ; ADD LR7 LR7 {{ cr.steps }}.L ; ADD LR6 LR6 {{ cr.rsteps }}.H ; DEC LR8 1 ;;
reduce:
    LD.MULT.CYCLIC LR6 {{ cr.rhs_start }} LR0 ;;
    {{ even(false) }}
    LD.MULT.CYCLIC LR6 {{ cr.rhs_start }} LR0 ; BNE LR8 CR1 odd ;;
last:
    MULT.RC.VE LR9 LR3 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
store:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.width }}.H tile ;;
    DEC LR5 1 ;;
    BEQ LR5 CR0 next_head ;;
    DEC LR13 1 ;;
    BEQ LR13 CR0 wrap_row ;;
    INC LR3 16 ;;
check_lane:
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR3 LR6 row ;;
    DEC LR3 128 ; INC LR2 1 ; B row ;;
wrap_row:
    ADD LR14 LR14 {{ cr.steps }}.H ; SET LR13 {{ cr.wrap }} ;;
    SET LR2 LR14 ;;
    {{ lane() }}
    B row ;;
next_head:
    ADD LR4 LR4 {{ cr.rhs_head }} ; DEC LR12 1 ;;
    BNE LR12 CR0 head ;;
    ADD LR4 LR4 {{ cr.rhs_group }} ; INC LR15 1 ;;
    BLT.S LR15 {{ cr.groups }}.H group ;;
    HALT ;;
