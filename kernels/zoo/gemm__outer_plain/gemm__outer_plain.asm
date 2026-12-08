{% macro load() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR15 {{ cr.in0_d1 }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load() }} ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.k }} ;;
    DEC LR9 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load() }} ;;
dot:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load() }} ; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR9 1 ; BNE LR9 CR0 dot ;;
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR10 1 ;;
    BEQ LR10 CR0 done ;;
    INC LR13 1 ; DEC LR15 1 ;;
    BEQ LR15 CR0 next_batch ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BNE LR13 LR12 row ;;
    SET LR13 CR0 ; INC LR8 1 ; B row ;;
next_batch:
    SET LR13 CR0 ; SET LR15 {{ cr.in0_d1 }} ; ADD LR14 LR14 {{ cr.batchstride }} ;;
    SET LR8 LR14 ; B row ;;
done:
    HALT ;;
