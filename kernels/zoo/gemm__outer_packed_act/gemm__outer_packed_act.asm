    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    DEC LR5 1 ; SET LR6 {{ cr.n }} ;;
channel:
    SET LR8 CR0 ; SET LR13 {{ cr.pairs }} ;;
row:
    SET LR11 LR9 ; SET LR4 LR8 ; SET LR14 {{ cr.chunks }} ;;
    DEC LR11 1 ; SUB LR4 LR4 {{ cr.pairs }} ;;
    LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
chunk:
    SET LR10 CR0 ; SET LR3 CR0 ; SET LR1 CR0 ;;
    INC LR3 127 ; INC LR1 127 ;;
    LD.MULT R0 LR11 {{ cr.w }} ; INC LR11 1 ;;
    LD.MULT R1 LR11 {{ cr.w }} ; INC LR11 1 ;;
{% if k % 128 %}
    BNE LR14 CR1 reduce ;;
    SET LR1 CR0 ;;
    INC LR1 {{ (k % 128) - 1 }} ;;
{% endif %}
reduce:
    ADD LR4 LR4 {{ cr.pairs }} ; LD.MULT.CYCLIC LR4 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR10 1 ; BLT.S LR10 LR1 reduce ;;
    BEQ LR10 LR1 reduce ;;
    DEC LR14 1 ; BNE LR14 CR1 chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 1 ; DEC LR13 1 ; BNE LR13 CR1 row ;;
    ADD LR9 LR11 CR1 ; DEC LR6 1 ; BNE LR6 CR1 channel ;;
    HALT ;;
