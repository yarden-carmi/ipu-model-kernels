{# Walk the flattened merge view, skipping the physical spatial-lane padding. #}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR12 {{ cr.in0_d3 }} ; SET LR13 {{ cr.in0_d2 }} ;;
    SET LR10 LR6 ; DEC LR5 1 ;;
row:
    SET LR4 {{ cr.minusone }} ; SET LR6 {{ cr.tiles }} ;;
    {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR3 LR11 ;;
    SET LR7 LR12 ; SET LR9 LR13 ; SET LR15 {{ cr.k }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
scalar:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; ADD LR2 LR2 {{ cr.pitch }} ; DEC LR7 1 ; BNE LR7 CR1 scalar_next ;;
    SUB LR2 LR2 LR14 ; SET LR7 {{ cr.in0_d3 }} ; INC LR3 1 ;;
    DEC LR9 1 ;;
    BNE LR9 CR0 spatial_next ;;
    ADD LR2 LR2 LR1 ; SET LR3 CR0 ; SET LR9 {{ cr.in0_d2 }} ; B scalar_next ;;
spatial_next:
    BNE LR3 {{ cr.width }} scalar_next ;;
    SET LR3 CR0 ; INC LR2 1 ;;
scalar_next:
    LD.MULT R0 LR2 {{ cr.in0 }} ; DEC LR15 1 ; BNE LR15 CR1 scalar ;;
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ; SET LR11 LR3 ;;
    SET LR12 LR7 ; SET LR13 LR9 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
