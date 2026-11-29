{% macro red(index, first, count, dest) %}
    MULT.RC.VE {{ index }} CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} {{ dest }} {{ count }}.L
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    SET LR3 {{ cr.slot128 }} ;;
    ADD LR9 LR3 LR3 ;;
plane:
    SET LR5 CR0 ; SET LR11 CR0 ; SET LR13 CR1 ;;
column:
    SET LR1 LR7 ; SET LR4 CR0 ; SET LR12 {{ cr.out0_d2 }} ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    BEQ LR4 CR0 top ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR3 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;
    B loaded ;;
top:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR3 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;
loaded:
    BEQ LR11 CR0 left ;;
    {{ red('LR5', true, cr.triple, 'LR4') }} ; ADD LR6 LR3 LR5 ;;
    {{ red('LR6', false, cr.triple, 'LR4') }} ; ADD LR10 LR9 LR5 ;;
    {{ red('LR10', false, cr.triple, 'LR4') }} ;;
    B second ;;
left:
    {{ red('LR5', true, cr.pair, 'LR4') }} ; ADD LR6 LR3 LR5 ;;
    {{ red('LR6', false, cr.pair, 'LR4') }} ; ADD LR10 LR9 LR5 ;;
    {{ red('LR10', false, cr.pair, 'LR4') }} ;;
second:
    {{ red('LR13', true, cr.triple, 'LR12') }} ; ADD LR6 LR3 LR13 ;;
    {{ red('LR6', false, cr.triple, 'LR12') }} ; ADD LR10 LR9 LR13 ;;
    {{ red('LR10', false, cr.triple, 'LR12') }} ; INC LR4 1 ;;
    INC LR12 1 ; BLT.S LR4 {{ cr.out0_d2 }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed_valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BEQ LR11 CR0 first_column ;;
    INC LR5 4 ; INC LR13 4 ; INC LR11 2 ;;
    BLT.S LR11 LR14 column ;;
    B next_plane ;;
first_column:
    INC LR5 3 ; INC LR13 4 ; INC LR11 2 ;;
    BLT.S LR11 LR14 column ;;
next_plane:
    ADD LR7 LR7 {{ cr.input_height }} ;;
    BLT.S LR7 LR15 plane ;;
    HALT ;;
