    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR10 {{ cr.spatial }} ;;
spatial:
    SET LR4 CR0 ; SET LR9 {{ cr.n }} ;;
channel:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR8 CR0 ;;
    INC LR8 3 ;;
plane:
    LD.MULT R0 LR4 {{ cr.w }} ; SET LR5 LR1 ; SET LR6 CR0 ;;
    INC LR4 1 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
{% if k > 1 %}
    DEC LR6 1 ;;
dot:
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.penultimate }} dot ;;
{% endif %}
{% if k > 1 %}    INC LR6 1 ;; {% endif %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    DEC LR8 1 ;;
    BNE LR8 CR0 plane ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; DEC LR9 1 ;;
    BNE LR9 CR0 channel ;;
    ADD LR1 LR1 {{ cr.k }} ; DEC LR10 1 ;;
    BNE LR10 CR0 spatial ;;
    HALT ;;
