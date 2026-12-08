    SET LR0 CR0 ; SET LR3 CR0 ; SET LR11 CR0 ;;
    DEC LR3 1 ; SET LR12 CR0 ;;
batch:
    SET LR13 CR0 ;;
yloop:
    SET LR14 CR0 ;;
xloop:
    SET LR8 CR0 ; SET LR6 CR0 ;;
    DEC LR8 1 ;;
block:
    ADD LR2 LR11 LR14 ; SET LR7 {{ cr.k }} ;;
    SUB LR2 LR2 {{ cr.width }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
dot:
    LD.MULT R0 LR2 {{ cr.in0 }} ; ADD LR2 LR2 {{ cr.width }} ;;
{% if k <= 16 %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
{% endif %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR7 1 ; BNE LR7 CR1 dot ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    BLT.S LR6 {{ cr.last }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.width }} xloop ;;
    INC LR13 1 ;;
    BLT.S LR13 {{ cr.height }} yloop ;;
    ADD LR11 LR11 {{ cr.batch_rows }} ; INC LR12 1 ;;
    BLT.S LR12 {{ cr.batch }} batch ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR6 1 ; DEC LR8 1 ; B block ;;
