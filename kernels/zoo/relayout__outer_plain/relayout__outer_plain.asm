    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ;;
    {% if in0_d1 <= 128 %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
channel_short:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR0 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.low_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% if in0_d1 > 64 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on_inv LR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    ACTIVATE.QUANTIZE identity {{ cr.high_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.channels_limit }} channel_short ;;
    {% else %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.channels_limit }} channel_short ;;
    {% endif %}
    HALT ;;
    {% else %}
channel:
    {% for tile in range((in0_d1 + 127) // 128) %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on LR0 ; INC LR2 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.low_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% if tile * 128 + 64 < in0_d1 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.STRIDE 64 off on_inv LR0 ;;
    ACTIVATE.QUANTIZE identity {% if tile * 128 + 128 >= in0_d1 %}{{ cr.high_tail }}{% else %}{{ cr.low_tail }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    {% endfor %}
    INC LR3 1 ; BLT.S LR3 {{ cr.channels_limit }} channel ;;
    HALT ;;
    {% endif %}
