    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR0 ;;
    SET LR2 CR0 ;;
    DEC LR1 1 ;;
loop:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% if in0_d1 <= 128 %}
    ACTIVATE.QUANTIZE identity {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ;;
    {% else %}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.channel_chunks }} full ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail_channels }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR3 CR0 ;;
    BEQ CR0 CR0 advance ;;
full:
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
advance:
    INC LR2 1 ;;
    {% endif %}
    BLT.S LR2 {{ cr.rows }} next ;;
    HALT ;;
next:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    BEQ CR0 CR0 loop ;;
