    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
feature:
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.w }} ;;
    INC LR1 1 ; LD.MULT R1 LR1 {{ cr.w }} ;;
    INC LR1 1 ;;
tile:
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR4 LR3 ; SET LR5 {{ cr.width }} ;;
    DEC LR5 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
{% if k > 1 %}
dot:
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ; ADD LR4 LR4 {{ cr.tiles }} ; INC LR5 1 ; BLT.S LR5 {{ cr.limit }} dot ;;
{% endif %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR5 1 ;;
    BEQ LR3 {{ cr.tile_end }} tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ; INC LR3 1 ; B tile ;;
tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
    BLT.S LR1 {{ cr.weight_end }} feature ;;
    HALT ;;
