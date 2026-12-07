{% macro step(first=false) %}
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; ADD LR7 LR7 {{ cr.tiles }} ; ADD LR8 LR8 LR13 ; DEC LR11 1 ; BNE LR11 CR1 reduce ;;
{% endmacro %}
{% macro output(half) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.{{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
{% endmacro %}
    SET LR4 {{ cr.b }} ;;
head:
    SET LR5 {{ cr.n }} ; SET LR9 CR0 ;;
column:
    SET LR6 LR1 ; SET LR12 {{ cr.tiles }} ;;
tile:
    SET LR7 LR6 ; SET LR8 LR2 ; SET LR11 {{ cr.k }} ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    {{ step(true) }}
    B store ;;
reduce:
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
    {{ step() }}
store:
    BEQ LR12 CR1 tail ;;
    {{ output('L') }}
    INC LR3 1 ; INC LR6 1 ; DEC LR12 1 ; B tile ;;
tail:
    {{ output('H') }}
    INC LR3 1 ; INC LR9 1 ;;
    DEC LR5 1 ; BNE LR5 CR1 column ;;
    ADD LR1 LR1 {{ cr.astep }} ; ADD LR2 LR2 {{ cr.head_rows }} ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    HALT ;;
