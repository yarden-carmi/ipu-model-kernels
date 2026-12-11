{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 {{ cr.minusone }} ; SET LR8 CR0 ;;
    SET LR9 CR0 ; SET LR10 {{ cr.rows }} ; SET LR11 CR0 ;;
    SET LR12 CR0 ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }} ;;
    {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR3 LR9 ;;
    SET LR13 LR11 ; SET LR14 LR12 ; SET LR7 {{ cr.k }} ;;
scalar:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR13 1 ; DEC LR7 1 ;;
    ADD LR2 LR2 {{ cr.stride }} ; BNE LR13 {{ cr.in0_d3 }} next ;;
    SET LR13 CR0 ; INC LR14 1 ;;
    BNE LR14 LR15 next ;;
    SET LR14 CR0 ; SUB LR2 LR2 LR1 ; INC LR3 1 ;;
    BNE LR3 {{ cr.last_lane }} next ;;
    SET LR3 CR0 ; ADD LR2 LR2 LR1 ;;
next:
    BNE LR7 CR0 scalar ;;
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; SET LR9 LR3 ;;
    SET LR11 LR13 ; SET LR12 LR14 ; DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
