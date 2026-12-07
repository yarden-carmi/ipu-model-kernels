    DEC LR8 1 ; DEC LR1 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_reciprocal }} LR8 ; INC LR8 1 {% if i == 4 %}; SET LR2 CR0{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.mask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_s0 }} {{ cr.recip_mask }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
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
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.channels }} channel ;;
    INC LR4 1 ; SET LR2 CR0 ;;
    BLT.S LR4 {{ cr.planes }} channel ;;
    HALT ;;
