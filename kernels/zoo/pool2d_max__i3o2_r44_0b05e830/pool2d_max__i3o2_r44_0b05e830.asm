{% macro reduce(index, first, count) %}
    MULT.RC.VE {{ index }} CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR4 {{ count }}.L
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR3 {{ cr.slot128 }} ;;
    ADD LR9 LR3 LR3 ;;
plane:
    SET LR2 LR12 ; SET LR11 CR0 ; SET LR5 CR0 ;;
column:
    SET LR4 CR0 ; SET LR6 LR1 ;;
row:
    SET LR8 LR6 ;;
    BEQ LR4 CR0 firstrow ;;
    DEC LR8 1 ;;
firstrow:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; SET LR7 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR3 ; INC LR7 1 ;;
    BEQ LR11 CR0 left ;;
    {{ reduce('LR5', true, cr.triple) }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR9 ; ADD LR10 LR3 LR5 ;;
    {{ reduce('LR10', false, cr.triple) }} ; ADD LR13 LR9 LR5 ;;
    {{ reduce('LR13', false, cr.triple) }} ;;
    B reduced ;;
left:
    {{ reduce('LR5', true, cr.pair) }} ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR9 ; ADD LR10 LR3 LR5 ;;
    {{ reduce('LR10', false, cr.pair) }} ; ADD LR13 LR9 LR5 ;;
    {{ reduce('LR13', false, cr.pair) }} ;;
reduced:
    INC LR4 1 ; INC LR6 2 ;;
    BLT.S LR4 {{ cr.out0_d2 }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    ADD LR2 LR2 {{ cr.out0_d1 }} ; INC LR11 1 ;;
    BEQ LR11 CR1 firstcol ;;
    INC LR5 2 ;;
    B colcheck ;;
firstcol:
    INC LR5 1 ;;
colcheck:
    BLT.S LR11 {{ cr.out0_d3 }} column ;;
    ADD LR1 LR1 {{ cr.in0_d2 }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.planes }} plane ;;
    HALT ;;
