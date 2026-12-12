{# Accumulate one output row, with independent batches in lanes. #}
{% macro mac(first=false) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 {{ cr.groups }} ;;
group:
    SET LR6 {{ cr.m }} ;;
row:
    SET LR7 {{ cr.n }} ; SET LR8 LR2 ;;
column:
    SET LR9 CR0 ;;
chunk:
    ADD LR10 LR1 LR9 ; ADD LR11 LR8 LR9 ; SET LR12 {{ cr.k }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    DEC LR12 1 ;;
    BEQ LR12 CR0 single ;;
    {{ mac(true) }} LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.tiles }} ;;
reduce:
    LD.MULT R0 LR11 {{ cr.in1 }} ; ADD LR11 LR11 {{ cr.bstride }} ; DEC LR12 1 ; BEQ LR12 CR1 last ;;
    {{ mac() }} LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; ADD LR10 LR10 {{ cr.tiles }} ; B reduce ;;
last:
    {{ mac() }} B store ;;
single:
    {{ mac(true) }} ;;
store:
    INC LR9 1 ;;
    BEQ LR9 {{ cr.tiles }} tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; B chunk ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; ADD LR8 LR8 {{ cr.tiles }} ; DEC LR7 1 ;;
    BNE LR7 CR0 column ;;
    ADD LR1 LR1 {{ cr.astep }} ; DEC LR6 1 ;;
    BNE LR6 CR0 row ;;
    ADD LR2 LR2 LR14 ; DEC LR5 1 ;;
    BNE LR5 CR0 group ;;
    HALT ;;
