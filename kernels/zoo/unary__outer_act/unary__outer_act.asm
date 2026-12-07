{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.recip_mask }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    DEC LR1 1 ;;
plane:
    SET LR2 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR7 LR1 ;;
    INC LR7 1 ;;
    LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
{% if chunks > 1 %}
chunk:
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 LR6 chunk ;;
{% endif %}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.mask }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.channels }} channel ;;
    INC LR4 1 ;;
    BLT.S LR4 {{ cr.planes }} plane ;;
    HALT ;;
