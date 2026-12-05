{# Stream the flattened merge view: columns advance by the spatial pitch,
   and a completed stored row advances the selected spatial lane. #}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR12 1 ;;
row:
    SET LR13 CR0 ; SET LR14 CR0 ;;
tile:
    SET LR1 LR8 ; SET LR2 LR9 ; SET LR3 LR10 ;;
    SET LR4 LR13 ; SET LR5 {{ cr.groups }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ;;
group:
    SET LR6 LR2 ; SET LR7 {{ cr.cols }} ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ; DEC LR7 2 ;;
{% if in0_d3 > 1 %}
col:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; ADD LR6 LR6 {{ cr.pitch }} ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR4 1 ; DEC LR7 1 ; BNE LR7 CR0 col ;;
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ;;
    INC LR1 1 ; INC LR3 1 ; DEC LR5 1 ;;
    BEQ LR3 {{ cr.spatial }} next_plane ;;
    BNE LR1 {{ cr.width }} group_done ;;
    SET LR1 CR0 ; INC LR2 1 ; B group_done ;;
next_plane:
    SET LR1 CR0 ; SET LR3 CR0 ; ADD LR2 LR2 LR15 ;;
group_done:
    BNE LR5 CR0 group ;;
    INC LR14 1 ; INC LR13 {{ k + 1 }} ;;
    BEQ LR14 {{ cr.tiles }} last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ;;
    SET LR8 LR1 ; SET LR9 LR2 ; SET LR10 LR3 ;;
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.rows }} row ;;
    HALT ;;
