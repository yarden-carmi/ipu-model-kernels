    SET LR0 CR0 ; SET LR8 CR0 ; SET LR11 CR0 ;;
tile:
    SET LR9 CR0 ; SET LR10 CR0 ; SET LR7 CR0 ;;
    SET LR12 LR8 ;;
row:
    SET LR3 LR11 ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ;;
panel:
    SET LR2 LR9 ; SET LR1 LR10 ; SET LR4 CR0 ;;
{% if in0_d2 > 128 %}
    BLT.S LR1 {{ cr.mid }} lane_ready ;;
    DEC LR1 128 ;;
lane_ready:
    SET LR4 CR0 ;;
{% endif %}
column:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; ADD LR2 LR2 {{ cr.pitch }} ;;
{% if in0_d3 > 1 %}
column_loop:
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR3 1 ; INC LR4 1 ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; ADD LR2 LR2 {{ cr.pitch }} ; BLT.S LR4 {{ cr.colend }} column_loop ;;
{% endif %}
    MULT.RC.VE LR0 LR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR5 1 ;;
    INC LR10 1 ;;
{% if in0_d2 > 128 %}
    BNE LR10 {{ cr.mid }} not_mid ;;
    INC LR9 1 ;;
not_mid:
{% endif %}
    BNE LR10 {{ cr.dim }} not_wrap ;;
    SET LR10 CR0 ; ADD LR9 LR9 {{ cr.wrap }} ;;
not_wrap:
    BLT.S LR5 LR15 panel ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
    ADD LR12 LR12 {{ cr.tiles }} ; INC LR7 1 ; BLT.S LR7 LR13 row ;;
    SET LR11 LR3 ; INC LR8 1 ; BLT.S LR8 LR14 tile ;;
    HALT ;;
