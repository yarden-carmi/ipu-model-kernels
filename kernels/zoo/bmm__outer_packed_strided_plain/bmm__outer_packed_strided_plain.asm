    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 {{ cr.hstride }} ; SET LR8 CR0 ;;
    ADD LR4 LR4 {{ cr.hstride }} ;;
    ADD LR4 LR4 {{ cr.hstride }} ;;
    ADD LR4 LR4 {{ cr.hstride }} ;;
batch:
    SET LR5 CR0 ; SET LR6 LR2 ; SET LR7 LR4 ;;
head:
    SET LR9 CR0 ; SET LR10 LR6 ; SET LR11 LR5 ;;
group:
    SET LR12 {{ cr.counts }}.H ;;
row:
    SET LR13 CR0 ;;
{% macro pair(first) %}
    LD.MULT R0 LR14 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR14 LR14 {{ cr.steps }}.L ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }} ; LD.MULT R0 LR14 {{ cr.in0 }} ; ADD LR3 LR3 {{ cr.steps }}.H ;;
    LD.MULT.CYCLIC LR3 {{ cr.in1 }} LR0 ; ADD LR11 LR11 {{ cr.astride }}.H ; ADD LR14 LR14 {{ cr.gstride }}.H ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.widths }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ADD LR3 LR3 {{ cr.steps }}.H ; SUB LR11 LR11 {{ cr.astride }}.H ; DEC LR1 1 ;;
{% endmacro %}
tile:
    SET LR14 LR10 ; ADD LR3 LR7 LR13 ; SET LR1 {{ cr.counts }}.L ;;
    {{ pair(true) }}
    BEQ LR1 CR0 store ;;
reduce:
    {{ pair(false) }}
    BNE LR1 CR0 reduce ;;
store:
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.tiles }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B next_row ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.widths }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ;;
    INC LR8 1 ; B tile ;;
next_row:
    INC LR8 1 ; INC LR11 4 ; DEC LR12 1 ;;
    SET LR13 CR0 ; BEQ LR12 CR0 next_group ;;
    INC LR13 128 ;;
    BLT.S LR11 LR13 row ;;
    DEC LR11 128 ; INC LR10 1 ; B row ;;
next_group:
    ADD LR10 LR10 {{ cr.gstride }}.L ; SET LR11 LR5 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.groups }}.L group ;;
    INC LR5 1 ; ADD LR7 LR7 {{ cr.hstride }} ;;
    BLT.S LR5 {{ cr.groups }}.H head ;;
    ADD LR2 LR2 {{ cr.astride }}.L ; ADD LR4 LR4 {{ cr.bstride }} ; DEC LR15 1 ;;
    BNE LR15 CR0 batch ;;
    HALT ;;
