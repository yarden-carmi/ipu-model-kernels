{# Dot products accumulate directly into successive packed output lanes. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR13 CR0 ; SET LR15 CR0 ;;
    INC LR15 128 ;;
group:
    SET LR2 LR1 ; SET LR3 {{ cr.mh2 }}.H ;;
head:
    SET LR4 {{ cr.mh2 }}.L ; SET LR7 CR0 ;;
row:
    SET LR6 LR2 ; SET LR11 {{ cr.n }} ;;
column:
    BLE.S LR11 CR1 single_column ;;
    SET LR8 LR15 ;;
    DEC LR8 1 ;;
    BEQ LR7 LR8 single_column ;;
    B paired_column ;;
single_column:
    SET LR8 LR5 ; SET LR9 LR6 ; SET LR10 LR14 ;;
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; BEQ LR10 CR1 first_tail ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.L ; INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ;;
more:
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ; BEQ LR10 CR1 last ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.L ; INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ; B more ;;
first_tail:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.widths }}.H ; B dot_done ;;
last:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.H {{ cr.qf_in0 }}.L ; AGG.SUM LR7 {{ cr.widths }}.H ;;
dot_done:
    INC LR7 1 ; ADD LR6 LR6 LR12 ; DEC LR11 1 ;;
    BNE LR7 LR15 no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ; SET LR7 CR0 ;;
    INC LR13 1 ;;
no_store:
    BNE LR11 CR0 column ;;
    ADD LR5 LR5 {{ cr.astride }} ; DEC LR4 1 ;;
    BNE LR4 CR0 row ;;
    BEQ LR7 CR0 head_done ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ostore }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ;;
head_done:
    ADD LR2 LR2 {{ cr.headstride }} ; DEC LR3 1 ;;
    BNE LR3 CR0 head ;;
    ADD LR1 LR1 {{ cr.groupstride }} ;;
    BNE LR1 {{ cr.groupend }} group ;;
    HALT ;;

{# Two adjacent columns share each loaded A chunk. #}
{% macro pair_dot(half, first) %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    ADD LR9 LR9 LR12 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }} ; LD.MULT R0 LR9 {{ cr.in1 }} ;;
    INC LR7 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.widths }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM{{ '.FIRST' if first else '' }} LR7 {{ cr.widths }}.{{ half }} ;;
    DEC LR7 1 ; SUB LR9 LR9 LR12 ;;
{% endmacro %}
paired_column:
    SET LR8 LR5 ; SET LR9 LR6 ; SET LR10 LR14 ;;
    BEQ LR10 CR1 pair_first_tail ;;
    {{ pair_dot('L', true) }}
    INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ;;
pair_more:
    BEQ LR10 CR1 pair_last ;;
    {{ pair_dot('L', false) }}
    INC LR8 1 ; INC LR9 1 ; DEC LR10 1 ; B pair_more ;;
pair_first_tail:
    {{ pair_dot('H', true) }}
    B pair_done ;;
pair_last:
    {{ pair_dot('H', false) }}
pair_done:
    INC LR7 1 ; ADD LR6 LR6 LR12 ; DEC LR11 1 ; B dot_done ;;
