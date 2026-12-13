{# Input rows are [batch, k, position tile]; output rows are [position, batch, channel tile]. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR14 CR0 ; DEC LR5 1 ;;
position:
    SET LR7 CR0 ; SET LR8 LR14 ;;
batch:
    SET LR4 CR0 ; SET LR9 {{ cr.otiles }} ; SET LR10 LR8 ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR10 ; SET LR11 {{ cr.k }} ;;
    SUB LR2 LR2 {{ cr.itiles }} ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.itiles }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR11 1 ;;
    BEQ LR11 CR0 last_tap ;;
tap:
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.itiles }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR11 1 ;;
    BNE LR11 CR0 tap ;;
last_tap:
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR8 LR2 {{ cr.itiles }} ; INC LR7 1 ;;
    BLT.S LR7 {{ cr.in0_d0 }} batch ;;
    INC LR6 1 ; INC LR1 1 ;;
    BLT.S LR6 {{ cr.in0_d1 }} next_position ;;
    HALT ;;
next_position:
    {% if in0_d1 > 128 %}
    {% if in0_d1 % 128 or in0_d1 >= 128 %}
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    BLT.S LR1 LR12 position ;;
    SET LR1 CR0 ; INC LR14 1 ; B position ;;
    {% endif %}
    {% else %}
    B position ;;
    {% endif %}
