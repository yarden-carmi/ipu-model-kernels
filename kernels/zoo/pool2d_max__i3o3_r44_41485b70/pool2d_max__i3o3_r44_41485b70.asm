{% if k == 3 %}
{% macro red(index, first, count) %}
    MULT.RC.VE {{ index }} CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX{{ '.FIRST' if first else '' }} LR4 {{ count }}.L
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.slot128 }} ; SET LR8 CR0 ; SET LR7 CR0 ;;
    ADD LR9 LR3 LR3 ;;
row3:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    BEQ LR8 CR0 top_row ;;
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR3 ;;
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;
    B loaded3 ;;
top_row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR3 ;;
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR9 ;;
loaded3:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 LR3 ;;
    {{ red('LR5', true, cr.pair) }} ;;
    {{ red('LR6', false, cr.pair) }} ; ADD LR10 LR9 LR5 ;;
    {{ red('LR10', false, cr.pair) }} ;;
    INC LR5 1 ; INC LR6 1 ;;
pixel3:
    {{ red('LR5', true, cr.triple) }} ; INC LR4 1 ;;
    {{ red('LR6', false, cr.triple) }} ; ADD LR10 LR9 LR5 ;;
    {{ red('LR10', false, cr.triple) }} ; INC LR5 2 ; INC LR6 2 ; BLT.S LR4 {{ cr.last_x }} pixel3 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR8 1 ;;
    BEQ LR8 {{ cr.out0_d2 }} next_plane ;;
    BEQ LR8 CR1 first_row ;;
    INC LR7 2 ;;
    SET LR1 LR7 ; B row3 ;;
first_row:
    INC LR7 1 ;;
    SET LR1 LR7 ; B row3 ;;
next_plane:
    SET LR8 CR0 ; INC LR7 3 ;;
    SET LR1 LR7 ;;
    BLT.S LR2 {{ cr.rows }} row3 ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 {{ cr.slot128 }} ;;
row:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    INC LR1 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR3 ;;
    INC LR1 1 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 {{ cr.slot128 }} ;;
pixel:
{% for i in range(4) %}
    MULT.RC.VE LR5 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX.FIRST LR4 {{ cr.pair }}.L ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; AGG.MAX LR4 {{ cr.pair }}.L ; INC LR5 2 ;;
    INC LR6 2 ; INC LR4 1 ;;
{% endfor %}
    BLT.S LR4 {{ cr.out0_d3 }} pixel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.rows }} row ;;
    HALT ;;
{% endif %}
