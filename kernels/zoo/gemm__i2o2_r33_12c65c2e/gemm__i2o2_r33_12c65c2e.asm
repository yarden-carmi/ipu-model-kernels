{% macro mac() %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR9 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.stride }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    SET LR11 LR7 ;;
batch:
    SET LR8 LR14 ; SET LR9 CR0 ; SET LR10 {{ cr.batchrows }} ;;
    SET LR12 LR15 ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }} ; SET LR5 LR12 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR8 ; SET LR1 {{ cr.kblocks }} ;;
inner:
{% for i in range(32) %}{{ mac() }}{% endfor %}
    DEC LR1 1 ;;
    BNE LR1 CR0 inner ;;
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; ADD LR12 LR12 LR13 ; INC LR9 1 ; DEC LR10 1 ;;
    BNE LR9 {{ cr.lanes }} next_row ;;
    SET LR9 CR0 ; INC LR8 1 ;;
next_row:
    BNE LR10 CR0 row ;;
    ADD LR14 LR14 {{ cr.batchstep }} ; ADD LR15 LR15 {{ cr.tiles }} ; DEC LR11 1 ;;
    BNE LR11 CR0 batch ;;
    HALT ;;
